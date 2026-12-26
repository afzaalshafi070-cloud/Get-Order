import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { motion, AnimatePresence, MotionConfig } from 'framer-motion'
import { supabase, supabaseConfig } from '../supabaseClient.js'
import { PLAN_TIERS, TIER_ORDER } from '../utils/plans.js'

const EASE = [0.16, 1, 0.3, 1]

const COPY = {
  en: {
    eyebrow: 'Built for Modern Restaurants, Cafes & Cloud Kitchens',
    heroTitle1: 'Stop Paying 30% Delivery Commissions.',
    heroTitle2: 'Own Your Tables, Riders & Profit.',
    heroLead:
      'One luxury platform combining QR Ordering, Counter POS & KOT Printing, Commission-Free Home Delivery, Rider GPS App, and Kitchen Costing — deployed in 3 minutes.',
    ctaStart: 'Start 14-Day Free Pro Trial',
    ctaLogin: 'Staff Login',
    trustLine: '14-day full Pro preview • No credit card • JazzCash / Easypaisa / Bank ready',
    navFeatures: 'Platform',
    navShowcase: 'Live Preview',
    navSavings: 'ROI',
    navPricing: 'Pricing',
    navFaq: 'FAQ',
    showcaseTitle: 'Four Synchronized Portals. Zero Friction.',
    showcaseSub: 'From the moment a guest scans a table or parcel QR to kitchen prep, rider dispatch, and daily profit — everything updates in real time.',
    roiTitle: 'See How Much Commission You Keep Every Month',
    roiSub: 'Food aggregators take 25–30% on every order. Turn repeat customers into direct QR orders.',
    pricingTitle: 'Simple, Transparent Plans That Pay For Themselves',
    pricingSub: 'Start with a 14-day full Pro preview. Downgrade, upgrade, or renew anytime via Bank, JazzCash, Easypaisa, or Raast.',
    faqTitle: 'Frequently Asked Questions',
    footerSub: 'Commission-free restaurant ordering, POS, rider tracking & kitchen costing.',
  },
  ur: {
    eyebrow: 'Modern Restaurants, Cafes aur Cloud Kitchens ke liye',
    heroTitle1: '30% Delivery Commission Band Karein.',
    heroTitle2: 'Apne Tables, Riders aur Munafa Khud Control Karein.',
    heroLead:
      'Ek luxury system mein QR Ordering, Counter POS & Thermal KOT Print, Commission-Free Home Delivery, Rider Live GPS App, aur Kitchen Costing — 3 minute mein shuru karein.',
    ctaStart: '14-Din Free Pro Trial Shuru Karein',
    ctaLogin: 'Staff Login',
    trustLine: '14-din full Pro preview • Koi card zaroori nahi • JazzCash / Easypaisa / Bank support',
    navFeatures: 'Features',
    navShowcase: 'Live Preview',
    navSavings: 'Bachat',
    navPricing: 'Pricing',
    navFaq: 'Sawaalat',
    showcaseTitle: '4 Synchronized Portals. Mukammal Control.',
    showcaseSub: 'Customer ke QR scan karne se lekar kitchen KOT, rider dispatch, delivery PIN, aur rozana profit tak har cheez real-time chalti hai.',
    roiTitle: 'Dekhein Har Mahine Kitna Commission Bach Sakta Hai',
    roiSub: 'Delivery apps har order par 25–30% kaat leti hain. Parcel par apna Delivery QR laga kar direct orders lein.',
    pricingTitle: 'Saaf Aur Asaan Plans — Pehle Din Se Paisa Wasool',
    pricingSub: 'Har naya restaurant 14 din ke Pro Trial se shuru hota hai. Baad mein Starter, Growth ya Pro choose karein.',
    faqTitle: 'Aksar Pooche Jane Wale Sawaalat',
    footerSub: 'Restaurants ke liye apna commission-free ordering, POS, rider app aur costing system.',
  },
}

const PORTALS = [
  {
    id: 'customer',
    label: 'Customer QR Menu',
    badge: '26 Languages + Dark Luxury',
    headline: 'Guests scan, browse in their language, and pay in seconds.',
    points: [
      'Auto brand colors extracted from your restaurant logo',
      'Dine-in Table QR, Takeaway QR, and Smart Area Delivery QR',
      'Live order timer, waiter/water/bill alerts, and Delivery PIN tracking',
    ],
    preview: {
      title: 'Saffron & Flame · Table T4',
      status: 'Cooking · Ready in 12m',
      rows: [
        ['2 × Chicken Biryani', 'PKR 1,300'],
        ['1 × Seekh Kabab Platter', 'PKR 1,450'],
        ['Delivery PIN (Verified)', '4829'],
      ],
    },
  },
  {
    id: 'counter',
    label: 'Counter POS',
    badge: 'Realtime + Thermal Print',
    headline: 'Every table, takeaway, and delivery order lands with instant chime.',
    points: [
      'One-tap Accept with prep timer, Serve, Mark Paid, and KOT/Bill thermal print',
      'JazzCash / Easypaisa / Raast claim verification queue with tamper protection',
      'Shift closing EOD report with tax, delivery totals, and cash breakdown',
    ],
    preview: {
      title: 'Counter Queue · Shift Live',
      status: '3 Active · PKR 14,850 Today',
      rows: [
        ['TABLE T4 · Online Claimed', 'Confirm Payment'],
        ['DELIVERY · Bahria Town', 'Rider Assigned'],
        ['TAKEAWAY · #1042', 'Print KOT / Bill'],
      ],
    },
  },
  {
    id: 'rider',
    label: 'Rider GPS App',
    badge: 'PIN Login + Handover PIN',
    headline: 'Your own delivery fleet without 3rd-party app commissions.',
    points: [
      'Riders get a dedicated mobile link + PIN with 15-second loud order alarm',
      'Live GPS sharing on customer map + WhatsApp/Call shortcuts',
      'Tamper-proof Delivery PIN ensures orders are handed over safely',
    ],
    preview: {
      title: 'Rider Portal · Hamza Ali',
      status: 'On Duty · 4.9 ★ (128 Deliveries)',
      rows: [
        ['Order #882 · DHA Phase 6', 'PKR 2,450 (Paid)'],
        ['Status: On The Way', 'GPS Live Sharing'],
        ['Handover Verification', 'Enter 4-Digit PIN'],
      ],
    },
  },
  {
    id: 'costing',
    label: 'Profit & Costing',
    badge: 'Pro Luxury Exclusive',
    headline: 'Know your exact plate margin and catch kitchen waste or theft.',
    points: [
      'Raw material stock with weighted-average purchase cost',
      'Recipe builder calculates exact COGS + overhead per dish automatically',
      'Waste & variance alerts highlight missing stock before profits leak',
    ],
    preview: {
      title: 'Kitchen Profit Engine',
      status: 'Avg Gross Margin: 64.2%',
      rows: [
        ['Chicken Biryani (Plate)', 'Cost Rs. 210 · 67%'],
        ['Zinger Burger', 'Cost Rs. 195 · 62%'],
        ['Cheese Variance Alert', 'Check Stock (-1.2 kg)'],
      ],
    },
  },
]

const FAQS = [
  {
    q: 'Kya iske liye kisi special hardware ya POS machine ki zaroorat hai?',
    a: 'Nahi. Yeh kisi bhi phone, tablet, ya laptop ke browser par chalta hai. Agar aap ke paas thermal printer hai toh Counter Dashboard se direct KOT aur Bill print bhi ho jata hai.',
  },
  {
    q: 'Customer online payment (JazzCash / Easypaisa / Bank) kaise karta hai?',
    a: 'Customer aap ke configured account ya QR par payment bhej kar claim submit karta hai. Counter staff apne phone/bank app mein receive check karke 1 click mein payment verify karta hai.',
  },
  {
    q: 'Agar main Starter plan loon toh baad mein Growth ya Pro par upgrade kar sakta hoon?',
    a: 'Ji haan! Har naya restaurant 14 din ke free Pro preview se shuru hota hai. Baad mein aap kisi bhi waqt Dashboard ke Subscription tab se plan upgrade ya renew kar sakte hain.',
  },
  {
    q: 'Kya ek se zyada branches chal sakti hain?',
    a: 'Pro Luxury plan mein aap multiple branches add kar sakte hain aur ek hi Brand Delivery QR se har area ka order automatic sahi open branch par route hota hai.',
  },
]

const CYCLES = [
  { id: 'month', label: 'Monthly', key: 'monthly', suffix: '/mo' },
  { id: 'six_months', label: '6 Months · Save 10%', key: 'sixMonths', suffix: '/6mo' },
  { id: 'year', label: 'Yearly · Save 17%', key: 'yearly', suffix: '/yr' },
]

export default function LandingPage() {
  const [lang, setLang] = useState('en')
  const [portalId, setPortalId] = useState('customer')
  const [cycle, setCycle] = useState('month')
  const [openFaq, setOpenFaq] = useState(0)
  const [ordersPerMonth, setOrdersPerMonth] = useState(250)
  const [avgTicket, setAvgTicket] = useState(1400)
  const [prices, setPrices] = useState({
    starter: { monthly: 3500, sixMonths: 19000, yearly: 35000 },
    growth: { monthly: 6500, sixMonths: 35000, yearly: 65000 },
    pro: { monthly: 12000, sixMonths: 65000, yearly: 120000 },
  })
  const [currency, setCurrency] = useState('PKR')
  const [platformLogo, setPlatformLogo] = useState('')

  useEffect(() => {
    let active = true
    if (!supabaseConfig.isConfigured) return undefined
    supabase.rpc('get_platform_branding').then(({ data, error }) => {
      if (!active || error) return
      const logo = typeof data?.logo_data === 'string' ? data.logo_data : ''
      setPlatformLogo(logo)
      const icon = document.querySelector('link[rel~="icon"]')
      if (icon) icon.href = logo || '/favicon.svg'
    }).catch(() => {})
    return () => {
      active = false
      const icon = document.querySelector('link[rel~="icon"]')
      if (icon) icon.href = '/favicon.svg'
    }
  }, [])

  const copy = COPY[lang]
  const activePortal = PORTALS.find(p => p.id === portalId) || PORTALS[0]
  const activeCycle = CYCLES.find(c => c.id === cycle) || CYCLES[0]

  useEffect(() => {
    if (!supabaseConfig.isConfigured) return
    supabase.rpc('get_subscription_price_info').then(({ data, error }) => {
      if (error || !data) return
      if (data.currency) setCurrency(data.currency)
      if (data.tiers) {
        setPrices({
          starter: {
            monthly: Number(data.tiers.starter?.monthly) || 3500,
            sixMonths: Number(data.tiers.starter?.six_months) || 19000,
            yearly: Number(data.tiers.starter?.yearly) || 35000,
          },
          growth: {
            monthly: Number(data.tiers.growth?.monthly) || 6500,
            sixMonths: Number(data.tiers.growth?.six_months) || 35000,
            yearly: Number(data.tiers.growth?.yearly) || 65000,
          },
          pro: {
            monthly: Number(data.tiers.pro?.monthly) || 12000,
            sixMonths: Number(data.tiers.pro?.six_months) || 65000,
            yearly: Number(data.tiers.pro?.yearly) || 120000,
          },
        })
      }
    }).catch(() => {})
  }, [])

  const monthlyGmv = ordersPerMonth * avgTicket
  const commissionSaved = Math.round(monthlyGmv * 0.28) - prices.growth.monthly

  return (
    <MotionConfig reducedMotion="user">
      <div className="lux-page">
        {/* ---------- Sticky Glass Navbar ---------- */}
        <header className="lux-nav">
          <div className="lux-container lux-nav__inner">
            <Link to="/" className="lux-brand">
              <span className="lux-brand__mark">{platformLogo ? <img src={platformLogo} alt="Get Order" /> : "GO"}</span>
              <span className="lux-brand__name">Get Order</span>
            </Link>

            <nav className="lux-nav__links" aria-label="Primary navigation">
              <a href="#features" className="lux-nav__link">{copy.navFeatures}</a>
              <a href="#showcase" className="lux-nav__link">{copy.navShowcase}</a>
              <a href="#savings" className="lux-nav__link">{copy.navSavings}</a>
              <a href="#pricing" className="lux-nav__link">{copy.navPricing}</a>
              <a href="#faq" className="lux-nav__link">{copy.navFaq}</a>
            </nav>

            <div className="lux-nav__actions">
              <button
                type="button"
                onClick={() => setLang(l => (l === 'en' ? 'ur' : 'en'))}
                className="lux-btn lux-btn--ghost lux-btn--sm"
                aria-label="Switch landing language"
              >
                {lang === 'en' ? 'Roman Urdu' : 'English'}
              </button>
              <Link to="/dashboard?mode=login" className="lux-btn lux-btn--ghost lux-btn--sm">
                {copy.ctaLogin}
              </Link>
              <Link to="/dashboard?mode=register" className="lux-btn lux-btn--gold lux-btn--sm">
                Start Free
              </Link>
            </div>
          </div>
        </header>

        {/* ---------- Hero Section ---------- */}
        <section className="lux-hero">
          <div className="lux-container lux-hero__grid">
            <motion.div
              initial={{ opacity: 0, y: 18 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: 0.55, ease: EASE }}
            >
              <span className="lux-eyebrow">★ {copy.eyebrow}</span>
              <h1 className="lux-hero__title">
                {copy.heroTitle1}{' '}
                <span className="lux-gold-text">{copy.heroTitle2}</span>
              </h1>
              <p className="lux-hero__lead">{copy.heroLead}</p>

              <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', alignItems: 'center' }}>
                <Link to="/dashboard?mode=register&tier=growth" className="lux-btn lux-btn--gold">
                  {copy.ctaStart} →
                </Link>
                <a href="#showcase" className="lux-btn lux-btn--ghost">
                  {copy.navShowcase}
                </a>
              </div>
              <div style={{ marginTop: 16, fontSize: 12, color: 'var(--lux-muted)' }}>
                {copy.trustLine}
              </div>
            </motion.div>

            {/* Luxury Animated Command Center Preview */}
            <motion.div
              initial={{ opacity: 0, y: 24, scale: 0.98 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              transition={{ duration: 0.65, delay: 0.1, ease: EASE }}
              className="lux-card lux-card--gold"
            >
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 16 }}>
                <div>
                  <div style={{ fontSize: 11, textTransform: 'uppercase', letterSpacing: '0.08em', color: 'var(--lux-gold-bright)', fontWeight: 800 }}>
                    Live Restaurant Operating System
                  </div>
                  <div style={{ fontFamily: 'var(--display)', fontSize: 19, fontWeight: 700, marginTop: 3 }}>
                    Karachi Bistro · Flagship
                  </div>
                </div>
                <span style={{
                  padding: '4px 10px', borderRadius: 999, fontSize: 11, fontWeight: 800,
                  background: 'rgba(74, 222, 128, 0.14)', color: '#86efac', border: '1px solid rgba(74, 222, 128, 0.3)',
                }}>
                  ● Realtime Sync
                </span>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 10, marginBottom: 16 }}>
                {[
                  ['Today Sales', 'PKR 84,200'],
                  ['Commission Saved', 'PKR 23,500'],
                  ['Kitchen Margin', '64.8%'],
                ].map(([k, v]) => (
                  <div key={k} style={{
                    padding: 12, borderRadius: 14, background: 'rgba(0,0,0,0.34)',
                    border: '1px solid var(--lux-border-soft)',
                  }}>
                    <div style={{ fontSize: 11, color: 'var(--lux-muted)' }}>{k}</div>
                    <div style={{ fontFamily: 'var(--display)', fontSize: 15, fontWeight: 800, marginTop: 4, color: '#fff' }}>{v}</div>
                  </div>
                ))}
              </div>

              <div style={{ display: 'grid', gap: 8 }}>
                {[
                  ['🍽️ Table T7', 'Biryani × 2, Mint Margarita × 2', 'Cooking · 9m'],
                  ['🛵 Delivery · DHA Ph 5', 'Paid via Raast · Rider Hamza', 'PIN: 7391'],
                  ['🧾 Kitchen Alert', 'Cheese stock below threshold', 'Costing Pro'],
                ].map(([title, sub, tag]) => (
                  <div key={title} style={{
                    display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10,
                    padding: '11px 13px', borderRadius: 13,
                    background: 'rgba(255,255,255,0.035)', border: '1px solid var(--lux-border-soft)',
                  }}>
                    <div>
                      <div style={{ fontWeight: 700, fontSize: 13 }}>{title}</div>
                      <div style={{ fontSize: 11, color: 'var(--lux-muted)', marginTop: 2 }}>{sub}</div>
                    </div>
                    <span style={{
                      fontSize: 11, fontWeight: 700, padding: '4px 9px', borderRadius: 999,
                      background: 'rgba(226,161,58,0.14)', color: 'var(--lux-gold-bright)', whiteSpace: 'nowrap',
                    }}>
                      {tag}
                    </span>
                  </div>
                ))}
              </div>
            </motion.div>
          </div>
        </section>

        {/* ---------- Bento Features ---------- */}
        <section id="features" className="lux-section">
          <div className="lux-container">
            <div className="lux-section__head">
              <span className="lux-eyebrow">Complete Restaurant Stack</span>
              <h2 className="lux-section__title">Everything You Need — Zero Extra Hardware</h2>
              <p className="lux-section__sub">
                Replace expensive POS software, printed menus, and high-commission delivery apps with one unified system.
              </p>
            </div>

            <div className="lux-bento">
              {[
                ['📲 Branded QR Ordering', 'Table, Takeaway & Delivery QRs auto-styled to your logo colors with 26-language support.'],
                ['⚡ Realtime Counter POS', 'Instant sound & visual arrival alerts, prep timers, KOT/Bill thermal printing, and shift closing.'],
                ['💳 Local Payment Verification', 'Accept JazzCash, Easypaisa, Raast & Bank transfers with anti-fraud staff verification.'],
                ['🛵 Dedicated Rider Portal', 'PIN-protected rider app with 15-sec alarm, live customer GPS map, and delivery PIN handover.'],
                ['📊 Kitchen Costing & Theft Alerts', 'Build recipes, calculate exact per-plate profit margins, and spot abnormal ingredient waste.'],
                ['🏢 Multi-Branch Routing', 'One brand delivery QR automatically routes customers to whichever branch covers their area.'],
              ].map(([title, desc], idx) => (
                <motion.div
                  key={title}
                  initial={{ opacity: 0, y: 16 }}
                  whileInView={{ opacity: 1, y: 0 }}
                  viewport={{ once: true, margin: '-40px' }}
                  transition={{ delay: idx * 0.05, duration: 0.4, ease: EASE }}
                  className="lux-card"
                >
                  <h3 style={{ margin: '0 0 8px', fontFamily: 'var(--display)', fontSize: 18, color: '#fff' }}>{title}</h3>
                  <p style={{ margin: 0, fontSize: 14, lineHeight: 1.6, color: 'var(--lux-muted)' }}>{desc}</p>
                </motion.div>
              ))}
            </div>
          </div>
        </section>

        {/* ---------- Interactive 4-Portal Showcase ---------- */}
        <section id="showcase" className="lux-section">
          <div className="lux-container">
            <div className="lux-section__head">
              <span className="lux-eyebrow">Interactive Architecture</span>
              <h2 className="lux-section__title">{copy.showcaseTitle}</h2>
              <p className="lux-section__sub">{copy.showcaseSub}</p>
            </div>

            <div style={{ display: 'flex', justifyContent: 'center', gap: 8, flexWrap: 'wrap', marginBottom: 24 }}>
              {PORTALS.map(p => (
                <button
                  key={p.id}
                  type="button"
                  onClick={() => setPortalId(p.id)}
                  className={`lux-btn ${portalId === p.id ? 'lux-btn--gold' : 'lux-btn--ghost'} lux-btn--sm`}
                >
                  {p.label}
                </button>
              ))}
            </div>

            <AnimatePresence mode="wait">
              <motion.div
                key={activePortal.id}
                initial={{ opacity: 0, y: 12 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -8 }}
                transition={{ duration: 0.25, ease: EASE }}
                className="lux-card"
                style={{ display: 'grid', gap: 28, gridTemplateColumns: 'repeat(auto-fit, minmax(280px, 1fr))', alignItems: 'center' }}
              >
                <div>
                  <span className="lux-eyebrow">{activePortal.badge}</span>
                  <h3 style={{ fontFamily: 'var(--display)', fontSize: 24, margin: '14px 0 12px', color: '#fff' }}>
                    {activePortal.headline}
                  </h3>
                  <div style={{ display: 'grid', gap: 10 }}>
                    {activePortal.points.map(pt => (
                      <div key={pt} style={{ display: 'flex', gap: 10, fontSize: 14, color: 'var(--lux-muted)', lineHeight: 1.55 }}>
                        <span style={{ color: 'var(--lux-gold)', fontWeight: 900 }}>✓</span>
                        <span>{pt}</span>
                      </div>
                    ))}
                  </div>
                </div>

                <div style={{
                  padding: 18, borderRadius: 18, background: 'rgba(0,0,0,0.45)',
                  border: '1px solid var(--lux-border)', display: 'grid', gap: 10,
                }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
                    <strong style={{ fontSize: 14 }}>{activePortal.preview.title}</strong>
                    <span style={{ fontSize: 11, color: 'var(--lux-gold-bright)', fontWeight: 700 }}>{activePortal.preview.status}</span>
                  </div>
                  {activePortal.preview.rows.map(([left, right]) => (
                    <div key={left} style={{
                      display: 'flex', justifyContent: 'space-between', gap: 10, padding: '10px 12px',
                      borderRadius: 11, background: 'rgba(255,255,255,0.04)', fontSize: 13,
                    }}>
                      <span>{left}</span>
                      <strong style={{ color: 'var(--lux-gold-bright)', fontFamily: 'var(--mono)' }}>{right}</strong>
                    </div>
                  ))}
                </div>
              </motion.div>
            </AnimatePresence>
          </div>
        </section>

        {/* ---------- ROI / Commission Savings Calculator ---------- */}
        <section id="savings" className="lux-section">
          <div className="lux-container">
            <div className="lux-section__head">
              <span className="lux-eyebrow">ROI Calculator</span>
              <h2 className="lux-section__title">{copy.roiTitle}</h2>
              <p className="lux-section__sub">{copy.roiSub}</p>
            </div>

            <div className="lux-card lux-card--gold" style={{ maxWidth: 820, margin: '0 auto', display: 'grid', gap: 24, gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', alignItems: 'center' }}>
              <div style={{ display: 'grid', gap: 18 }}>
                <div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 13, marginBottom: 6 }}>
                    <span>Monthly Direct Delivery Orders</span>
                    <strong style={{ color: 'var(--lux-gold-bright)' }}>{ordersPerMonth} orders</strong>
                  </div>
                  <input
                    type="range" min={50} max={1500} step={25}
                    value={ordersPerMonth} onChange={e => setOrdersPerMonth(Number(e.target.value))}
                    className="lux-range"
                  />
                </div>
                <div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 13, marginBottom: 6 }}>
                    <span>Average Order Value</span>
                    <strong style={{ color: 'var(--lux-gold-bright)' }}>{currency} {avgTicket.toLocaleString()}</strong>
                  </div>
                  <input
                    type="range" min={400} max={5000} step={100}
                    value={avgTicket} onChange={e => setAvgTicket(Number(e.target.value))}
                    className="lux-range"
                  />
                </div>
              </div>

              <div style={{
                padding: 20, borderRadius: 18, background: 'rgba(0,0,0,0.45)',
                border: '1px solid var(--lux-border)', textAlign: 'center',
              }}>
                <div style={{ fontSize: 12, color: 'var(--lux-muted)' }}>Estimated Net Monthly Savings (vs 28% App Fee)</div>
                <div className="lux-gold-text" style={{ fontFamily: 'var(--display)', fontSize: 36, fontWeight: 800, margin: '8px 0' }}>
                  {currency} {Math.max(0, commissionSaved).toLocaleString()}
                </div>
                <div style={{ fontSize: 12, color: 'var(--lux-muted)', marginBottom: 14 }}>
                  Monthly Direct Sales: {currency} {monthlyGmv.toLocaleString()}
                </div>
                <Link to="/dashboard?mode=register&tier=growth" className="lux-btn lux-btn--gold lux-btn--sm" style={{ width: '100%' }}>
                  Claim Your Direct Delivery QR →
                </Link>
              </div>
            </div>
          </div>
        </section>

        {/* ---------- 3-Tier Luxury Pricing ---------- */}
        <section id="pricing" className="lux-section">
          <div className="lux-container">
            <div className="lux-section__head">
              <span className="lux-eyebrow">3 Plans · Built to Scale</span>
              <h2 className="lux-section__title">{copy.pricingTitle}</h2>
              <p className="lux-section__sub">{copy.pricingSub}</p>

              <div style={{ marginTop: 22 }}>
                <div className="lux-cycle-toggle" role="group" aria-label="Billing cycle">
                  {CYCLES.map(c => (
                    <button
                      key={c.id}
                      type="button"
                      onClick={() => setCycle(c.id)}
                      className={`lux-cycle-btn${cycle === c.id ? ' is-active' : ''}`}
                    >
                      {c.label}
                    </button>
                  ))}
                </div>
              </div>
            </div>

            <div className="lux-pricing-grid">
              {TIER_ORDER.map(tid => {
                const tier = PLAN_TIERS[tid]
                const tp = prices[tid] || tier.defaults
                const priceVal = Number(tp[activeCycle.key]) || 0
                const featured = tid === 'growth'
                return (
                  <div key={tid} className={`lux-card${featured ? ' lux-card--gold' : ''}`} style={{ display: 'flex', flexDirection: 'column', justifyContent: 'space-between', gap: 18 }}>
                    <div>
                      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
                        <h3 style={{ margin: 0, fontFamily: 'var(--display)', fontSize: 22, color: '#fff' }}>{tier.name}</h3>
                        <span style={{
                          fontSize: 11, fontWeight: 800, padding: '4px 10px', borderRadius: 999,
                          background: featured ? 'var(--lux-gold)' : 'rgba(255,255,255,0.08)',
                          color: featured ? '#140f08' : 'var(--lux-gold-bright)',
                        }}>
                          {tier.badge}
                        </span>
                      </div>
                      <p style={{ fontSize: 13, color: 'var(--lux-muted)', margin: '8px 0 18px', minHeight: 38 }}>{tier.tagline}</p>

                      <div style={{ fontFamily: 'var(--display)', fontSize: 32, fontWeight: 800, color: '#fff', marginBottom: 18 }}>
                        {currency} {priceVal.toLocaleString()}
                        <span style={{ fontSize: 13, fontWeight: 500, color: 'var(--lux-muted)' }}>{activeCycle.suffix}</span>
                      </div>

                      <div style={{ display: 'grid', gap: 9 }}>
                        {tier.features.map(f => (
                          <div key={f} style={{ display: 'flex', gap: 8, fontSize: 13, color: '#e6dfd0', lineHeight: 1.45 }}>
                            <span style={{ color: 'var(--lux-gold)', fontWeight: 900 }}>✓</span>
                            <span>{f}</span>
                          </div>
                        ))}
                      </div>
                    </div>

                    <Link
                      to={`/dashboard?mode=register&tier=${tid}`}
                      className={`lux-btn ${featured ? 'lux-btn--gold' : 'lux-btn--ghost'}`}
                      style={{ width: '100%' }}
                    >
                      Start 14-Day Trial ({tier.name}) →
                    </Link>
                  </div>
                )
              })}
            </div>
          </div>
        </section>

        {/* ---------- FAQ ---------- */}
        <section id="faq" className="lux-section">
          <div className="lux-container" style={{ maxWidth: 800 }}>
            <div className="lux-section__head">
              <span className="lux-eyebrow">Questions</span>
              <h2 className="lux-section__title">{copy.faqTitle}</h2>
            </div>

            <div style={{ display: 'grid', gap: 10 }}>
              {FAQS.map((item, idx) => {
                const open = openFaq === idx
                return (
                  <div key={item.q} className="lux-card" style={{ padding: '16px 20px' }}>
                    <button
                      type="button"
                      onClick={() => setOpenFaq(open ? -1 : idx)}
                      aria-expanded={open}
                      style={{
                        width: '100%', background: 'transparent', border: 'none', color: '#fff',
                        display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 12,
                        textAlign: 'left', fontSize: 15, fontWeight: 700, cursor: 'pointer', padding: 0,
                      }}
                    >
                      <span>{item.q}</span>
                      <span style={{ color: 'var(--lux-gold)', fontSize: 18 }}>{open ? '−' : '+'}</span>
                    </button>
                    <AnimatePresence initial={false}>
                      {open && (
                        <motion.p
                          initial={{ opacity: 0, height: 0 }}
                          animate={{ opacity: 1, height: 'auto' }}
                          exit={{ opacity: 0, height: 0 }}
                          transition={{ duration: 0.22, ease: EASE }}
                          style={{ margin: '10px 0 0', fontSize: 14, lineHeight: 1.6, color: 'var(--lux-muted)', overflow: 'hidden' }}
                        >
                          {item.a}
                        </motion.p>
                      )}
                    </AnimatePresence>
                  </div>
                )
              })}
            </div>
          </div>
        </section>

        {/* ---------- Footer ---------- */}
        <footer className="lux-section" style={{ padding: '36px 0' }}>
          <div className="lux-container" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 16, flexWrap: 'wrap' }}>
            <div>
              <div className="lux-brand__name">Get Order</div>
              <div style={{ fontSize: 12, color: 'var(--lux-muted)', marginTop: 4 }}>{copy.footerSub}</div>
            </div>
            <div style={{ display: 'flex', gap: 16, fontSize: 13 }}>
              <Link to="/dashboard?mode=register" style={{ color: 'var(--lux-gold-bright)', textDecoration: 'none', fontWeight: 700 }}>Register Restaurant</Link>
              <Link to="/dashboard?mode=login" style={{ color: 'var(--lux-muted)', textDecoration: 'none' }}>Counter Login</Link>
            </div>
          </div>
        </footer>
      </div>
    </MotionConfig>
  )
}
