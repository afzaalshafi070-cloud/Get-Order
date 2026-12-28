import { getOrCreateDeviceToken } from '../utils/device.js'
import { useCallback, useEffect, useRef, useState } from 'react'
import { motion } from 'framer-motion'
import { supabase } from '../supabaseClient.js'
import { useRealtimeOrders } from '../hooks/useRealtimeOrders.js'
import { playDingDong, unlockAudio } from '../utils/audio.js'
import { getEffectiveTier, hasFeature, PLAN_TIERS } from '../utils/plans.js'
import UpgradeGate from '../components/UpgradeGate.jsx'
import LoginGate from '../components/LoginGate.jsx'
import OrderCard from '../components/OrderCard.jsx'
import KitchenDisplay from '../components/KitchenDisplay.jsx'
import CounterPaymentQueue from '../components/CounterPaymentQueue.jsx'
import EODReport from '../components/EODReport.jsx'
import LogoUploader from '../components/LogoUploader.jsx'
import MenuEditor from '../components/MenuEditor.jsx'
import CostingCenter from '../components/CostingCenter.jsx'
import QRCodes from '../components/QRCodes.jsx'
import DeliveryAreas from '../components/DeliveryAreas.jsx'
import TaxSettings from '../components/TaxSettings.jsx'
import SettingsCenter from '../components/SettingsCenter.jsx'
import BillingPanel from '../components/BillingPanel.jsx'
import PrintableTicket from '../components/PrintableTicket.jsx'
import DashboardNav, { NAV_ITEMS } from '../components/dashboard/DashboardNav.jsx'
import ShiftStats from '../components/dashboard/ShiftStats.jsx'
import ArrivalToast from '../components/dashboard/ArrivalToast.jsx'
import BrandSplash from '../components/BrandSplash.jsx'
import { locationLabel } from '../utils/locationLabel.js'
import { applyTheme, applyBrandSurface, applyColorMode } from '../utils/theme.js'
import { MENU as STARTER_MENU } from '../data/menu.js'
import { ensureAnonymousAuth, getOrCreateTabSecret, clearAnonymousAuth } from '../utils/auth.js'
import { useT } from '../i18n/useT.js'

const HEARTBEAT_MS = 15 * 1000

function tabStyle(active) {
  return {
    border: 'none',
    borderRadius: 8,
    padding: '8px 16px',
    fontSize: 13,
    fontWeight: 700,
    background: active
      ? 'var(--brand-primary)'
      : 'var(--paper-dim)',
    color: active
      ? 'var(--brand-primary-text)'
      : 'var(--ink)'
  }
}


function WhatsAppForm({ initial, onSave }) {
  const [val, setVal] = useState(initial || '')
  const [saving, setSaving] = useState(false)
  const [saved, setSaved] = useState(false)
  useEffect(() => { setVal(initial || '') }, [initial])
  const submit = async (e) => {
    e.preventDefault()
    setSaving(true)
    setSaved(false)
    await onSave(val)
    setSaving(false)
    setSaved(true)
    setTimeout(() => setSaved(false), 2000)
  }
  return (
    <form onSubmit={submit} style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
      <input
        value={val}
        onChange={e => setVal(e.target.value)}
        placeholder="e.g. 03001234567 or +923001234567"
        style={{
          border: '1px solid var(--line)', borderRadius: 8, padding: '10px 12px', fontSize: 15
        }}
      />
      <button type="submit" disabled={saving} style={{
        background: 'var(--brand-primary)', color: 'var(--brand-primary-text)',
        border: 'none', borderRadius: 8, padding: '10px 14px', fontWeight: 700, fontSize: 13,
        opacity: saving ? 0.6 : 1, cursor: 'pointer'
      }}>{saving ? 'Saving…' : saved ? '✓ Saved' : 'Save WhatsApp'}</button>
    </form>
  )
}

export default function CounterDashboard() {
  const [session, setSession] = useState(null)
  // Restaurant intro (logo) shown once each time a session becomes active
  // (after a fresh login or a silent resume).
  const [showSplash, setShowSplash] = useState(false)
  const [loginError, setLoginError] = useState(null)
  const [planInfo, setPlanInfo] = useState(null)
  const [paymentAccounts, setPaymentAccounts] = useState([])
  const [showPayPopup, setShowPayPopup] = useState(false)
  const [loginLoading, setLoginLoading] = useState(false)
  const [loginBranches, setLoginBranches] = useState([])
  const [pendingLogin, setPendingLogin] = useState(null)
  const [showEOD, setShowEOD] = useState(false)
  const [tab, setTab] = useState('orders')
  const [resuming, setResuming] = useState(true)
  // { order, type: 'kot' | 'bill' }
  const [printJob, setPrintJob] = useState(null)
  const { t } = useT()

  // ============================================================
  // PRINT KOT / BILL
  // ============================================================
  useEffect(() => {
    if (!printJob?.order) return

    const printTimer = setTimeout(() => {
      window.print()
    }, 50)

    const clear = () => {
      setPrintJob(null)
    }

    window.addEventListener('afterprint', clear)

    return () => {
      clearTimeout(printTimer)
      window.removeEventListener('afterprint', clear)
    }
  }, [printJob])

  // ============================================================
  // NEW ORDER SOUND
  // ============================================================
  const handleNewOrder = useCallback(() => {
    playDingDong()
  }, [])

  const { orders, alerts, isConnected, error: realtimeError } = useRealtimeOrders(
    session?.id,
    {
      onNewOrder: handleNewOrder,
      shiftStartedAt:
        session?.shift_started_at || session?.created_at
    }
  )

  // ============================================================
  // NEW ORDER ARRIVAL TOAST
  // Fires for pending orders whose id was not seen before.
  // The first load only records ids, so old orders don't toast.
  // ============================================================
  const [arrival, setArrival] = useState(null)
  const seenOrderIdsRef = useRef(null)
  useEffect(() => {
    const ids = orders.map(o => o.id)
    if (seenOrderIdsRef.current === null) {
      seenOrderIdsRef.current = new Set(ids)
      return
    }
    const fresh = orders.find(o => !seenOrderIdsRef.current.has(o.id) && o.status === 'pending')
    seenOrderIdsRef.current = new Set(ids)
    if (fresh) {
      const where = fresh.fulfillment === 'delivery' ? 'Delivery'
        : fresh.fulfillment === 'takeaway' ? 'Takeaway'
        : locationLabel(fresh.table_id)
      setArrival({ key: `${fresh.id}-${Date.now()}`, title: 'New order', detail: where })
    }
  }, [orders])

  // ============================================================
  // LOGIN / NEW SHIFT SYSTEM
  //
  // RULES:
  // 1. Active shift + live heartbeat (another tab/device open):
  //    - Normal login BLOCKED ("already active on another device")
  //    - Silent refresh (same tab reload) ALLOWED
  //
  // 2. Active shift + stale heartbeat (browser closed a while ago):
  //    - Resume SAME session (orders stay intact)
  //    - Do NOT create a new shift
  //
  // 3. No active shift but old closed shift exists:
  //    - Create a NEW session
  //
  // 4. No previous session:
  //    - Activation code required
  // ============================================================
  const login = async (name, pin, activationCode = '', branchId = null) => {
    const confirmingBranch = Boolean(branchId && pendingLogin)
    const loginName = confirmingBranch ? pendingLogin.name : name
    const loginPin = confirmingBranch ? pendingLogin.pin : pin
    const loginCode = confirmingBranch ? pendingLogin.activationCode : activationCode
    setLoginLoading(true)
    setLoginError(null)
    try {
      // Branch selection keeps the same anonymous identity and tab secret used
      // for the rate-limited PIN preflight. A fresh login still gets a clean identity.
      if (!confirmingBranch) {
        try {
          await supabase.auth.signOut({ scope: 'local' })
        } catch (e) {
          console.warn('Pre-login signOut:', e)
        }
        clearAnonymousAuth()
      }

      // Fresh anonymous session – ensureAnonymousAuth now waits until
      // the client actually has a usable session (fixes post-close-shift race)
      const user = await ensureAnonymousAuth()
      if (!user) throw new Error('Authentication required')

      // Double-check the client really has a session before RPC
      const { data: sessCheck } = await supabase.auth.getSession()
      if (!sessCheck?.session?.user) {
        // One more hard retry
        await new Promise(r => setTimeout(r, 300))
        const { data: retry } = await supabase.auth.getSession()
        if (!retry?.session?.user) throw new Error('Authentication required')
      }

      const tabSecret = confirmingBranch ? pendingLogin.tabSecret : getOrCreateTabSecret()
      const deviceToken = confirmingBranch ? pendingLogin.deviceToken : getOrCreateDeviceToken()

      const { data, error } = await supabase.rpc('staff_login_branch', {
        p_restaurant_name: loginName,
        p_pin: loginPin,
        p_activation_code: loginCode,
        p_tab_secret: tabSecret,
        p_silent: false,
        p_device_token: deviceToken,
        p_branch_id: branchId,
      })
      if (error) throw error
      if (data?.branch_selection_required && Array.isArray(data.branches) && data.branches.length > 1) {
        setPendingLogin({ name: loginName, pin: loginPin, activationCode: loginCode, tabSecret, deviceToken })
        setLoginBranches(data.branches)
        return
      }
      if (!data?.ok || !data.session) {
        throw new Error(data?.code || 'LOGIN_FAILED')
      }

      setLoginBranches([])
      setPendingLogin(null)

      const created = data.session

      // First restaurant gets the familiar starter menu; all later shifts
      // are copied server-side by staff_login.
      if (data.new_restaurant) {
        const seedRows = STARTER_MENU.flatMap((section, sIdx) =>
          section.items.map((item, iIdx) => ({
            session_id: created.id,
            category: section.category,
            name: item.name,
            price: item.price,
            sort_order: sIdx * 100 + iIdx,
          }))
        )
        const { error: seedError } = await supabase.from('menu_items').insert(seedRows)
        if (seedError) throw seedError
      }

      let createdSess = created
      try {
        if (createdSess?.id && createdSess.logo_url) {
          localStorage.setItem(`tableorder:logo:${createdSess.id}`, createdSess.logo_url)
          if (createdSess.theme) localStorage.setItem(`tableorder:theme:${createdSess.id}`, JSON.stringify(createdSess.theme))
        }
      } catch {}
      setSession(createdSess)
      setShowSplash(true)
      applyTheme(createdSess.theme || {})
      applyBrandSurface(createdSess.theme || {})
      applyColorMode('light')
      unlockAudio()
      setPlanInfo(data.plan || null)
      setPaymentAccounts(Array.isArray(data.payment_accounts) ? data.payment_accounts : [])
      if (data.plan?.payment_due) setTab('subscription')
    } catch (err) {
      console.error('Staff login failed:', err)
      const msg = err?.message || err?.error_description || String(err) || ''
      if (msg.includes('INVALID_PIN') || msg.includes('INVALID_BRANCH')) {
        setLoginBranches([])
        setPendingLogin(null)
        setLoginError(t('err_wrong_pin'))
      } else if (msg.includes('RESTAURANT_ALREADY_ACTIVE')) {
        setLoginError(t('err_active_elsewhere'))
      } else if (msg.includes('STAFF_LOGIN_TEMPORARILY_BLOCKED') || msg.includes('RATE_LIMIT')) {
        setLoginError('Bahut zyada galat PIN. 10 minute baad dobara koshish karein.')
      } else if (msg.includes('INVALID_PIN') || msg.includes('Invalid PIN')) {
        setLoginError(t('err_wrong_pin'))
      } else if (msg.includes('NEW_DEVICE_RECOVERY_CODE_REQUIRED')) {
        setLoginError(t('err_new_device'))
      } else if (msg.includes('INVALID_ACTIVATION_CODE')) {
        setLoginError(t('err_bad_activation'))
      } else if (msg.includes('PLAN_SOLD_OUT') || msg.includes('PLAN_EXPIRED')) {
        setLoginError(t('err_expired'))
      } else if (msg.includes('RESTAURANT_NOT_PROVISIONED')) {
        setLoginError(t('err_not_provisioned'))
      } else if (msg.includes('Anonymous') || msg.toLowerCase().includes('sign in')) {
        setLoginError('Supabase Anonymous Sign-Ins enable nahi hain. Supabase Dashboard → Authentication → Providers mein Anonymous enable karein.')
      } else if (msg.includes('Authentication required') || msg.includes('JWT') || msg.includes('not authenticated')) {
        setLoginError(t('err_auth'))
      } else {
        // Show real error so we can diagnose if it happens again
        setLoginError(t('err_generic', { msg: msg.slice(0, 120) || 'Supabase connection/settings check karein.' }))
      }
    } finally {
      setLoginLoading(false)
    }
  }

  // ============================================================
  // AUTO LOGIN / REFRESH
  // Same tab keeps a tab secret + anonymous auth in sessionStorage.
  // A new tab gets a different anonymous identity and cannot resume.
  // ============================================================
  useEffect(() => {
    async function resumeExistingLogin() {
      // Attempt silent resume on every document start, not only a browser
      // "reload". Mobile browsers can discard an idle tab and restore it as
      // a fresh navigation; skipping that case incorrectly sends staff to login.
      try {
        await ensureAnonymousAuth()
        const tabSecret = getOrCreateTabSecret()
        const { data, error } = await supabase.rpc('staff_resume', { p_tab_secret: tabSecret })
        if (!error && data?.ok && data.session) {
          let sess = data.session
          // Re-read the authoritative branding row on resume. The staff_resume
          // RPC may contain a stale branding snapshot; blindly preferring a
          // browser cache can also resurrect an older logo after refresh.
          try {
            if (sess?.id) {
              const { data: freshBrand, error: brandReadError } = await supabase
                .from('sessions')
                .select('id, logo_url, theme')
                .eq('id', sess.id)
                .maybeSingle()
              if (!brandReadError && freshBrand) {
                sess = {
                  ...sess,
                  logo_url: freshBrand.logo_url || null,
                  theme: freshBrand.theme || sess.theme || {},
                }
                if (freshBrand.logo_url) localStorage.setItem(`tableorder:logo:${sess.id}`, freshBrand.logo_url)
                if (freshBrand.theme) localStorage.setItem(`tableorder:theme:${sess.id}`, JSON.stringify(freshBrand.theme))
              } else {
                // If the direct branding read is blocked by RLS/network, the
                // session RPC can still contain an older logo snapshot. Prefer
                // the cache written only after LogoUploader confirms the DB save.
                const cached = localStorage.getItem(`tableorder:logo:${sess.id}`)
                if (cached) sess = { ...sess, logo_url: cached }
                const cachedT = localStorage.getItem(`tableorder:theme:${sess.id}`)
                if (cachedT) {
                  try { sess = { ...sess, theme: JSON.parse(cachedT) } } catch {}
                }
              }
              if (!sess.theme || (typeof sess.theme === 'object' && !Object.keys(sess.theme || {}).length)) {
                const cachedT = localStorage.getItem(`tableorder:theme:${sess.id}`)
                if (cachedT) sess = { ...sess, theme: JSON.parse(cachedT) }
              }
            }
          } catch (brandResumeError) {
            console.warn('Could not refresh restaurant branding:', brandResumeError)
          }
          setSession(sess)
          setShowSplash(true)
          applyTheme(sess.theme || {})
          applyBrandSurface(sess.theme || {})
          applyColorMode('light')
          unlockAudio()
          setPlanInfo(data.plan || null)
          setPaymentAccounts(Array.isArray(data.payment_accounts) ? data.payment_accounts : [])
          if (data.plan?.payment_due) setTab('subscription')
        }
      } catch (err) {
        console.warn('Silent staff resume failed:', err)
      } finally {
        setResuming(false)
      }
    }
    resumeExistingLogin()
  }, [])

  // ============================================================
  // LIVE SHIFT HEARTBEAT
  //
  // A Chrome tab closing cannot be trusted to complete an async
  // Supabase update. Instead the active tab renews a short lease.
  // If the browser is closed/crashes, the lease stops and another
  // login can reclaim the stale shift after SESSION_LEASE_MS.
  // ============================================================
  useEffect(() => {
    if (!session?.id) return undefined

    let consecutiveDenied = 0
    let stopped = false
    let heartbeatInFlight = false
    const beat = async () => {
      if (stopped || heartbeatInFlight) return
      heartbeatInFlight = true
      try {
        // Supabase handles normal token refresh. Re-authentication belongs
        // to the document-start resume path, not every 15-second heartbeat:
        // creating a new anonymous identity here could invalidate this lease.
        const { data, error } = await supabase.rpc('staff_heartbeat', {
          p_session_id: session.id,
          p_tab_secret: getOrCreateTabSecret(),
        })
        if (stopped) return
        // Network/auth transport errors are transient. Never log staff out
        // unless the server explicitly confirms that the lease is invalid.
        if (error) {
          console.warn('Staff heartbeat temporarily unavailable:', error.message || error)
          return
        }
        if (data === true) {
          consecutiveDenied = 0
          return
        }
        if (data === false) {
          consecutiveDenied += 1
          if (consecutiveDenied >= 2) setSession(current => current?.id === session.id ? null : current)
        }
      } catch (error) {
        console.warn('Staff heartbeat failed temporarily:', error?.message || error)
      } finally {
        heartbeatInFlight = false
      }
    }

    beat()
    const timer = window.setInterval(beat, HEARTBEAT_MS)
    const onVisible = () => { if (document.visibilityState === 'visible') beat() }
    document.addEventListener('visibilitychange', onVisible)
    window.addEventListener('pageshow', beat)
    window.addEventListener('focus', beat)
    window.addEventListener('online', beat)

    return () => {
      stopped = true
      window.clearInterval(timer)
      document.removeEventListener('visibilitychange', onVisible)
      window.removeEventListener('pageshow', beat)
      window.removeEventListener('focus', beat)
      window.removeEventListener('online', beat)
    }
  }, [session?.id])

  // ============================================================
  // LOGO / THEME
  // ============================================================
  const saveWhatsApp = async (raw) => {
    const cleaned = String(raw || '').trim()
    let base = session.theme || {}
    if (typeof base === 'string') {
      try { base = JSON.parse(base) } catch { base = {} }
    }
    const nextTheme = { ...base, whatsapp: cleaned || null }
    const { error } = await supabase.from('sessions').update({ theme: nextTheme }).eq('id', session.id)
    if (error) {
      alert('WhatsApp save nahi ho saka: ' + (error.message || ''))
      return
    }
    setSession(prev => ({ ...prev, theme: nextTheme, whatsapp: cleaned || null }))
  }

  const handleLogoApplied = (logo_url, theme) => {
    setSession(prev => ({
      ...prev,
      logo_url,
      theme
    }))
    // Persist logo locally so refresh does not lose it if RPC payload is incomplete
    try {
      if (session?.id && logo_url) {
        localStorage.setItem(`tableorder:logo:${session.id}`, logo_url)
        if (theme) localStorage.setItem(`tableorder:theme:${session.id}`, JSON.stringify(theme))
      }
    } catch {}
    applyTheme(theme)
    applyBrandSurface(theme)
  }

  // ============================================================
  // CLOSE CURRENT SHIFT
  //
  // IMPORTANT:
  // Current session becomes CLOSED.
  // It is NOT deleted.
  // Next login creates a NEW session.
  // ============================================================
  const closeShift = async () => {
    if (!session?.id) return

    const sessionId = session.id
    const tabSecret = getOrCreateTabSecret()

    try {
      // Close via security-definer RPC.
      // Direct sessions UPDATE is blocked by RLS: is_staff_for_session()
      // requires is_active=true, so setting is_active=false always failed
      // silently and the shift stayed open on the server.
      let closed = false
      try {
        const { data, error } = await supabase.rpc('staff_close_shift', {
          p_session_id: sessionId,
          p_tab_secret: tabSecret,
        })
        if (error) throw error
        closed = Boolean(data?.ok)
      } catch (rpcErr) {
        console.warn('staff_close_shift RPC failed, trying fallback:', rpcErr)
        try {
          await supabase
            .from('sessions')
            .update({ is_active: false, closed_at: new Date().toISOString() })
            .eq('id', sessionId)
        } catch {}
        try {
          await supabase.rpc('staff_logout', {
            p_session_id: sessionId,
            p_tab_secret: tabSecret,
          })
          closed = true
        } catch (e) {
          console.warn('Fallback logout failed:', e)
        }
      }

      if (!closed) {
        setLoginError('Shift close nahi ho saki. Supabase SQL Editor me FIX_CLOSE_SHIFT.sql run karein, phir dobara try karein.')
        return
      }

      clearAnonymousAuth()
      try {
        await supabase.auth.signOut({ scope: 'local' })
      } catch (e) {
        console.warn('SignOut failed:', e)
      }

      await new Promise(resolve => setTimeout(resolve, 300))

      setShowEOD(false)
      setLoginError(null)
      setSession(null)
    } catch (err) {
      console.error('Close shift error:', err)
      setLoginError('Shift close mein error: ' + (err?.message || 'Unknown'))
    }
  }

  // ============================================================
  // LOGOUT
  // ============================================================
  const logout = async ({ requireServerConfirmation = false } = {}) => {
    let serverConfirmed = !session?.id
    if (session?.id) {
      try {
        const { data, error } = await supabase.rpc('staff_logout', {
          p_session_id: session.id,
          p_tab_secret: getOrCreateTabSecret(),
        })
        if (error) throw error
        serverConfirmed = data === true
      } catch (logoutError) {
        console.warn('Staff logout was not confirmed by the server:', logoutError)
      }
    }

    // A branch switch must never proceed if the old session still has staff access.
    if (requireServerConfirmation && !serverConfirmed) {
      return { ok: false, message: 'Server ne current session logout confirm nahi ki. Isi branch mein logged in rahein aur dobara try karein.' }
    }

    clearAnonymousAuth()
    try {
      await supabase.auth.signOut({ scope: 'local' })
    } catch {}
    setLoginError(null)
    setSession(null)
    return { ok: true, serverConfirmed }
  }

  const switchBranchFromSettings = async (branch) => {
    if (!branch?.id || branch.id === session?.branch_id) {
      return { ok: false, message: 'Ye branch pehle se current hai.' }
    }

    const unsettledOrders = orders.filter(order =>
      order.status !== 'cancelled' && !(order.status === 'served' && order.paid_at)
    )
    if (unsettledOrders.length > 0) {
      setTab('orders')
      return {
        ok: false,
        message: 'Branch badalne se pehle tamam open aur unpaid orders complete karein.',
      }
    }

    if (alerts.length > 0) {
      setTab('orders')
      return {
        ok: false,
        message: 'Branch badalne se pehle pending customer requests clear karein.',
      }
    }

    const confirmed = window.confirm(
      `Current branch session logout hogi. ${branch.branch_name} par jane ke liye dobara login karke branch select karni hogi. QR codes aur existing session data move nahi hoga. Kya continue karein?`
    )
    if (!confirmed) return { ok: false, message: 'Branch switch cancel kar diya.' }

    const loggedOut = await logout({ requireServerConfirmation: true })
    if (!loggedOut?.ok) {
      return { ok: false, message: loggedOut?.message || 'Server logout confirm nahi hui. Current branch session active rakhi gayi hai.' }
    }
    return { ok: true }
  }

  // ============================================================
  // ACCEPT ORDER
  // ============================================================
  const acceptOrder = async (order, minutes) => {
    const m = parseInt(minutes, 10)
    const hasTimer = Number.isFinite(m) && m > 0
    const { error } = await supabase
      .from('orders')
      .update({
        status: 'cooking',
        prep_minutes: hasTimer ? m : null,
        prep_ready_at: hasTimer ? new Date(Date.now() + m * 60000).toISOString() : null,
      })
      .eq('id', order.id)
    if (error) alert('Order accept nahi ho saka: ' + error.message)
  }

  // ============================================================
  // BILLING CLOSED (Served -> Paid)
  // ============================================================
  const markPaid = async order => {
    if (!session?.id || !order?.id) return
    const confirmed = window.confirm('Kya customer se cash payment receive ho chuki hai?')
    if (!confirmed) return

    const { data, error } = await supabase.rpc('staff_mark_order_paid', {
      p_session_id: session.id,
      p_tab_secret: getOrCreateTabSecret(),
      p_order_id: order.id,
      p_payment_method: 'CASH',
    })

    if (error) {
      const message = error.message || 'Unknown error'
      if (message.includes('QR_PAYMENT_REVIEW_PENDING')) {
        alert('Is order ki QR payment verification pending hai. Pehle QR payment verify ya reject karein.')
      } else {
        alert('Payment record nahi ho saki: ' + message)
      }
      return
    }

    if (!data?.ok) alert('Payment record confirm nahi ho saka. Dobara status check karein.')
  }

  // ============================================================
  // SERVE ORDER
  // ============================================================
  const serveOrder = async order => {
    // Delivery completion belongs to the rider PIN-verification workflow.
    // Marking a delivery as served here hides it from the Rider Portal while
    // leaving its rider assignment open.
    if (order?.fulfillment === 'delivery') {
      alert('Delivery ko Counter se served mark nahi kar sakte. Rider App mein customer PIN verify karke delivery complete karein.')
      return
    }
    await supabase
      .from('orders')
      .update({
        status: 'served'
      })
      .eq('id', order.id)
  }

  // ============================================================
  // RESOLVE TABLE ALERT
  // ============================================================
  const resolveTableAlerts = async tableId => {
    if (!session?.id) return

    await supabase
      .from('alerts')
      .update({ resolved: true })
      .eq('session_id', session.id)
      .eq('table_id', tableId)
  }

  const resolveSingleAlert = async alertId => {
    if (!session?.id || !alertId) return
    const { error } = await supabase
      .from('alerts')
      .update({ resolved: true, resolved_at: new Date().toISOString() })
      .eq('session_id', session.id)
      .eq('id', alertId)
    if (error) console.error('Could not resolve service request:', error)
  }

  // ============================================================
  // TAX SETTINGS
  // ============================================================
  const updateTaxSettings = async (
    taxPercent,
    taxLabel
  ) => {
    if (!session?.id) return

    const {
      error
    } = await supabase
      .from('sessions')
      .update({
        tax_percent: taxPercent,
        tax_label: taxLabel
      })
      .eq('id', session.id)

    if (error) {
      setLoginError(
        'Tax settings save nahi ho sakin.'
      )
      return
    }

    setSession(prev => ({
      ...prev,
      tax_percent: taxPercent,
      tax_label: taxLabel
    }))
  }

  // ============================================================
  // LOADING SCREEN
  // ============================================================
  if (resuming) {
    return (
      <div
        className="screen"
        style={{
          alignItems: 'center',
          justifyContent: 'center'
        }}
      />
    )
  }

  // ============================================================
  // LOGIN SCREEN
  // ============================================================
  if (!session) {
    return (
      <LoginGate
        onSubmit={login}
        error={loginError}
        loading={loginLoading}
        branches={loginBranches}
        onBranchSelect={(branchId) => pendingLogin && login(pendingLogin.name, pendingLogin.pin, pendingLogin.activationCode, branchId)}
        onClearBranches={() => { setLoginBranches([]); setPendingLogin(null) }}
      />
    )
  }

  // ============================================================
  // ACTIVE ORDERS
  // ============================================================
  const activeOrders = orders.filter(
    order =>
      !(order.status === 'served' && order.paid_at) &&
      order.status !== 'cancelled'
  )

  // ============================================================
  // ALERTS BY TABLE
  // ============================================================
  const alertsByTable = alerts.reduce(
    (map, alert) => {
      map[alert.table_id] =
        map[alert.table_id] || {}

      if (alert.type !== 'bill' || !alert.order_id) map[alert.table_id][alert.type] = true
      if (alert.type === 'bill' && alert.order_id) {
        map[alert.table_id].billOrderIds = map[alert.table_id].billOrderIds || []
        map[alert.table_id].billOrderIds.push(alert.order_id)
      }

      return map
    },
    {}
  )

  // ============================================================
  // MAIN DASHBOARD
  // ============================================================
  return (
    <>
    {showSplash && (
      <BrandSplash
        logoUrl={session.logo_url}
        name={session.restaurant_name}
        ready
        onDone={() => setShowSplash(false)}
      />
    )}
    <div className="screen dash-root" onPointerDown={unlockAudio}>
      <DashboardNav
        active={tab}
        onSelect={setTab}
        restaurantName={session.restaurant_name}
        logoUrl={session.logo_url}
      />
      <ArrivalToast arrival={arrival} onDone={() => setArrival(null)} />
      <div className="dash-main">

      {planInfo?.payment_due && (
        <div style={{
          margin: '10px 12px', padding: '12px 14px', borderRadius: 12,
          background: '#fef2f2', border: '2px solid #fca5a5', color: '#991b1b'
        }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
            <strong>{t('dash_overdue')}</strong>
            <button type="button" onClick={() => { setShowPayPopup(false); setTab('subscription') }} style={{
              background: '#dc2626', color: '#fff', border: 'none', borderRadius: 8, padding: '6px 12px', fontWeight: 700
            }}>{t('dash_renew')}</button>
          </div>
          {planInfo.grace_ends_at && (
            <div style={{ fontSize: 12, marginTop: 6 }}>
              {t('dash_grace', { date: new Date(planInfo.grace_ends_at).toLocaleString() })}
            </div>
          )}
        </div>
      )}

      {/* ======================================================
          HEADER — neutral title bar; navigation lives in the sidebar / bottom bar
      ====================================================== */}
      <header className="dash-header">
        <div>
          <div className="dash-header__title">
            {NAV_ITEMS.find(i => i.id === tab) ? (NAV_ITEMS.find(i => i.id === tab).label || t(NAV_ITEMS.find(i => i.id === tab).labelKey)) : t('dash_title_default')}
          </div>
          <div className="dash-header__sub">{session.restaurant_name} · {t('dash_counter')}</div>
        </div>
        <button
          type="button"
          onClick={() => setTab('subscription')}
          className="lux-tier-pill"
          title="View or upgrade subscription plan"
        >
          <span className="lux-tier-pill__dot" />
          <span>
            {planInfo?.status === 'trial'
              ? 'Trial · Pro Preview'
              : `${PLAN_TIERS[getEffectiveTier(planInfo)]?.name || 'Growth'} Plan`}
          </span>
        </button>
      </header>

      {/* ======================================================
          LOGO UPLOAD
      ====================================================== */}
      {!session.logo_url && (
        <div style={{ padding: 16 }}>
          <LogoUploader
            sessionId={session.id}
            onApplied={handleLogoApplied}
          />
        </div>
      )}

      {/* ======================================================
          MENU
      ====================================================== */}
      {tab === 'kitchen' ? (

        <KitchenDisplay
          orders={activeOrders}
          onAccept={acceptOrder}
          onServe={serveOrder}
          isConnected={isConnected}
          connectionError={realtimeError}
        />

      ) : tab === 'menu' ? (

        <MenuEditor
          sessionId={session.id}
          planInfo={planInfo}
          onUpgrade={() => setTab('subscription')}
        />

      ) : tab === 'costing' ? (

        hasFeature(planInfo, 'costing_center')
          ? <CostingCenter sessionId={session.id} />
          : <div style={{ padding: 'var(--dash-pad)' }}><UpgradeGate featureKey="costing_center" onUpgrade={() => setTab('subscription')} /></div>

      ) : tab === 'qr' ? (

        <QRCodes
          restaurantId={session.restaurant_id}
          qrSecret={session.qr_secret}
          restaurantName={session.restaurant_name}
          logoUrl={session.logo_url}
          sessionId={session.id}
          theme={session.theme || {}}
        />


      ) : tab === 'subscription' ? (

        <BillingPanel
          planInfo={planInfo}
          paymentAccounts={paymentAccounts}
          restaurantName={session?.restaurant_name}
          session={session}
          onPlanRefresh={async () => {
            try {
              const secret = getOrCreateTabSecret()
              const { data } = await supabase.rpc('staff_resume', { p_tab_secret: secret })
              if (data?.plan) setPlanInfo(data.plan)
              if (Array.isArray(data?.payment_accounts)) setPaymentAccounts(data.payment_accounts)
            } catch {}
          }}
        />

      ) : tab === 'settings' ? (

        <SettingsCenter
          session={session}
          setSession={setSession}
          onLogoApplied={handleLogoApplied}
          updateTaxSettings={updateTaxSettings}
          planInfo={planInfo}
          paymentAccounts={paymentAccounts}
          onPlanRefresh={async () => {
            try {
              const secret = getOrCreateTabSecret()
              const { data } = await supabase.rpc('staff_resume', { p_tab_secret: secret })
              if (data?.plan) setPlanInfo(data.plan)
              if (Array.isArray(data?.payment_accounts)) setPaymentAccounts(data.payment_accounts)
            } catch {}
          }}
          onCloseShift={() => setShowEOD(true)}
          onLogout={logout}
          onBranchSwitch={switchBranchFromSettings}
          onUpgrade={() => setTab('subscription')}
        />

      ) : (

        // ====================================================
        // ORDERS
        // ====================================================
        <>
        <CounterPaymentQueue session={session} orders={activeOrders} />
        <ShiftStats orders={orders} />

        {alerts.length > 0 && (
          <section aria-label="Customer service requests" style={{ margin: '12px 16px 4px', padding: 14, borderRadius: 12, border: '1px solid var(--line)', background: 'var(--paper)' }}>
            <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8, marginBottom: 10 }}>
              <strong style={{ fontSize: 15 }}>Customer requests</strong>
              <span style={{ fontSize: 12, fontWeight: 700, color: 'var(--text-muted)' }}>{alerts.length} waiting</span>
            </div>
            <div style={{ display: 'grid', gap: 8 }}>
              {alerts.map(item => (
                <div key={item.id} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, padding: '10px 12px', borderRadius: 9, background: 'var(--paper-dim)', border: '1px solid var(--line)' }}>
                  <div style={{ minWidth: 0 }}>
                    <div style={{ fontWeight: 700, fontSize: 14 }}>{locationLabel(item.table_id)} · {{ waiter: 'Waiter needed', water: 'Water requested', bill: 'Bill requested' }[item.type] || 'Customer request'}</div>
                    <div style={{ fontSize: 11, color: 'var(--text-muted)', marginTop: 3 }}>{new Date(item.created_at).toLocaleTimeString()}</div>
                  </div>
                  <button type="button" onClick={() => resolveSingleAlert(item.id)} style={{ flex: '0 0 auto', border: 0, borderRadius: 8, padding: '8px 12px', background: 'var(--brand-primary)', color: 'var(--brand-primary-text)', fontWeight: 700 }}>Done</button>
                </div>
              ))}
            </div>
          </section>
        )}

        <div
          className="order-grid"
          style={{
            padding: 16,
            overflowY: 'auto'
          }}
        >

          {activeOrders.length === 0 && (
            <div
              style={{
                gridColumn: '1 / -1',
                textAlign: 'center',
                color: 'var(--text-muted)',
                padding: '40px 0'
              }}
            >
              {t('dash_empty')}
            </div>
          )}

          {activeOrders.map(order => (

            <motion.div
              key={order.id}
              className="dash-order-wrap"
              initial={{ opacity: 0, y: -16, scale: 0.98 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              transition={{ type: 'spring', stiffness: 380, damping: 30 }}
              whileHover={{ y: -2 }}
            >
            <OrderCard
              order={order}
              hasWaterAlert={
                !!alertsByTable[
                  order.table_id
                ]?.water
              }
              hasWaiterAlert={
                !!alertsByTable[
                  order.table_id
                ]?.waiter
              }
              hasBillAlert={
                !!alertsByTable[
                  order.table_id
                ]?.bill || alertsByTable[order.table_id]?.billOrderIds?.includes(order.id)
              }
              onAccept={acceptOrder}
              onServe={serveOrder}
              onMarkPaid={markPaid}
              onResolveAlert={
                resolveTableAlerts
              }
              onPrint={(order, type = 'kot') => setPrintJob({ order, type })}
            />
            </motion.div>

          ))}

        </div>
        </>
      )}

      {/* ======================================================
          PRINTABLE KOT / BILL
      ====================================================== */}
      <PrintableTicket
        order={printJob?.order}
        ticketType={printJob?.type || 'kot'}
        restaurantName={
          session.restaurant_name
        }
        ntnNumber={(typeof session.theme === 'string' ? (() => { try { return JSON.parse(session.theme) } catch { return {} } })() : (session.theme || {})).ntn_number}
        strnNumber={(typeof session.theme === 'string' ? (() => { try { return JSON.parse(session.theme) } catch { return {} } })() : (session.theme || {})).strn_number}
      />

      {/* ======================================================
          END OF DAY / CLOSE SHIFT
      ====================================================== */}
      {showEOD && (
        <EODReport
          restaurantName={
            session.restaurant_name
          }
          orders={orders}
          sessionOpenedAt={
            session.shift_started_at ||
            session.created_at
          }
          onClose={() =>
            setShowEOD(false)
          }
          onCloseShift={closeShift}
        />
      )}

      {/* ======================================================
          RESPONSIVE ORDER GRID
      ====================================================== */}
      <style>{`
        .order-grid {
          display: grid;
          grid-template-columns: repeat(2, 1fr);
          gap: 12px;
          align-content: start;
        }

        @media (min-width: 900px) {
          .order-grid {
            grid-template-columns: repeat(3, 1fr);
          }
        }

        @media (max-width: 600px) {
          .order-grid {
            grid-template-columns: 1fr;
          }
        }
      `}</style>

      </div>
    </div>
    </>
  )
}
