import { useCallback, useEffect, useState } from 'react'
import { supabase } from '../supabaseClient.js'

const box = { marginTop: 10, padding: 11, borderRadius: 11, border: '1px solid var(--border, var(--line))', background: 'var(--brand-soft)', color: 'var(--ink)' }
export default function CustomerPaymentPanel({ sessionId, tableId, order, whatsapp, paymentMethods = [] }) {
  const [payment, setPayment] = useState(null)
  const [deliveryPin, setDeliveryPin] = useState(null)
  const [billRequest, setBillRequest] = useState({ requested: false })
  const [selectedMethodId, setSelectedMethodId] = useState('')
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState('')
  const load = useCallback(async () => {
    if (!sessionId || !order?.id) return
    const [{ data: p }, { data: d }, { data: b }] = await Promise.all([
      supabase.rpc('customer_get_payment_status', { p_session_id: sessionId, p_table_id: tableId, p_order_id: order.id }),
      (order.fulfillment === 'delivery' || String(order.table_id || '').toLowerCase().startsWith('delivery'))
        ? supabase.rpc('customer_get_delivery_pin', { p_session_id: sessionId, p_table_id: tableId, p_order_id: order.id })
        : Promise.resolve({ data: null }),
      (!order.fulfillment || order.fulfillment === 'dine_in')
        ? supabase.rpc('customer_get_order_bill_status', { p_session_id: sessionId, p_table_id: tableId, p_order_id: order.id })
        : Promise.resolve({ data: null }),
    ])
    if (p?.ok) setPayment(p)
    if (d?.ok) setDeliveryPin(d)
    if (b?.ok) setBillRequest(b)
  }, [sessionId, tableId, order?.id, order?.fulfillment, order?.table_id])
  useEffect(() => {
    load().catch(() => {})
    const timer = setInterval(() => load().catch(() => {}), 5000)
    return () => clearInterval(timer)
  }, [load, order.id])

  const requestBill = async () => {
    setBusy(true); setMessage('')
    try {
      const { data, error } = await supabase.rpc('customer_request_order_bill', { p_session_id: sessionId, p_table_id: tableId, p_order_id: order.id })
      if (error) throw error
      if (!data?.ok) throw new Error(data?.code || 'Bill request could not be sent.')
      setBillRequest({ requested: true, created_at: data.created_at || new Date().toISOString() })
    } catch (e) { setMessage(e.message || 'Bill request could not be sent. Please try again.') }
    finally { setBusy(false) }
  }

  const startQrPayment = async () => {
    if (!selectedMethodId) { setMessage('Select a payment method first.'); return }
    setBusy(true); setMessage('')
    try {
      const { error } = await supabase.rpc('customer_begin_online_payment', { p_session_id: sessionId, p_table_id: tableId, p_order_id: order.id, p_method_id: selectedMethodId })
      if (error) throw error
      await load()
    } catch (e) { setMessage(e.message || 'Could not start QR payment.') }
    finally { setBusy(false) }
  }

  const claim = async () => {
    setBusy(true); setMessage('')
    try {
      const { data, error } = await supabase.rpc('customer_submit_payment_claim', { p_session_id: sessionId, p_table_id: tableId, p_order_id: order.id })
      if (error) throw error
      if (!data?.ok) throw new Error(data?.error || data?.code || 'Payment claim was not accepted.')
      // Reflect the accepted claim immediately; the next poll confirms the
      // authoritative server status even if a follow-up read is temporarily slow.
      setPayment(prev => ({ ...(prev || {}), status: data.status || 'PAYMENT_CLAIMED' }))
      // The PAYMENT_CLAIMED state already confirms receipt; avoid a stale success
      // toast if the authoritative refresh immediately returns a rejection.
      await load()
    } catch (e) { setMessage(e.message || 'Payment claim could not be sent. Please try again.') }
    finally { setBusy(false) }
  }

  const retryPayment = async () => {
    if (!payment?.payment_method_id) { setMessage('Please contact the restaurant to restart this payment.'); return }
    setBusy(true); setMessage('')
    try {
      const { error } = await supabase.rpc('customer_begin_online_payment', { p_session_id: sessionId, p_table_id: tableId, p_order_id: order.id, p_method_id: payment.payment_method_id })
      if (error) throw error
      await load()
      setMessage('Payment attempt restarted. Complete the transfer, then submit your claim.')
    } catch (e) { setMessage(e.message || 'Could not restart payment.') }
    finally { setBusy(false) }
  }
  const wa = String(whatsapp || '').replace(/\D/g, '').replace(/^0/, '92')
  const status = payment?.status || 'NONE'
  const showPayment = status !== 'NONE'
  const isDelivery = order.fulfillment === 'delivery' || String(order.table_id || '').toLowerCase().startsWith('delivery')
  const pinActive = deliveryPin?.pin_status === 'ACTIVE' && deliveryPin?.delivery_pin
  const isDineIn = !isDelivery && order.fulfillment !== 'takeaway' && !String(order.table_id || '').toLowerCase().startsWith('takeaway')
  const selectedMethod = paymentMethods.find(method => method.id === (payment?.payment_method_id || selectedMethodId))
  if (!showPayment && !isDelivery && !isDineIn) return null
  return <div style={box}>
    {isDineIn && order.status === 'served' && !order.paid_at && status === 'NONE' && !billRequest.requested && <>
      <div style={{ fontSize: 12, marginBottom: 8 }}>Finished your meal? Request the final bill from the counter.</div>
      <button type="button" disabled={busy} onClick={requestBill} style={{ width: '100%', border: 0, borderRadius: 8, padding: 10, background: 'var(--brand-primary)', color: 'var(--brand-primary-text)', fontWeight: 800 }}>{busy ? 'Requesting…' : 'Request Bill'}</button>
    </>}
    {isDineIn && billRequest.requested && status === 'NONE' && !order.paid_at && <>
      <div style={{ fontWeight: 800, fontSize: 13 }}>Bill requested</div>
      <div style={{ fontSize: 12, marginTop: 5 }}>Restaurant staff has been notified. You can pay cash at the counter or choose QR payment below.</div>
      {paymentMethods.length > 0 && <div style={{ marginTop: 10 }}>
        <select value={selectedMethodId} onChange={e => setSelectedMethodId(e.target.value)} disabled={busy} style={{ width: '100%', padding: 10, borderRadius: 8, border: '1px solid var(--line)', background: 'var(--paper)', color: 'var(--ink)' }}>
          <option value=''>Choose QR payment method</option>
          {paymentMethods.map(method => <option key={method.id} value={method.id}>{method.display_name}</option>)}
        </select>
        <button type='button' disabled={busy || !selectedMethodId} onClick={startQrPayment} style={{ width: '100%', marginTop: 8, border: 0, borderRadius: 8, padding: 10, background: 'var(--brand-primary)', color: 'var(--brand-primary-text)', fontWeight: 800 }}>{busy ? 'Preparing…' : 'Pay by QR'}</button>
      </div>}
    </>}
    {showPayment && <>
      <div style={{ fontWeight: 800, fontSize: 13 }}>Payment: {status.replaceAll('_', ' ')}</div>
      {payment.method_name && <div style={{ fontSize: 12, marginTop: 3 }}>{payment.method_name} · PKR {Number(payment.amount || order.total || 0).toFixed(0)}</div>}
      {status === 'PAYMENT_PENDING' && selectedMethod?.qr_url && <img src={selectedMethod.qr_url} alt={`${selectedMethod.display_name} QR`} style={{ display: 'block', width: 'min(100%, 260px)', maxHeight: 260, objectFit: 'contain', margin: '10px auto', borderRadius: 10, background: '#fff' }} />}
      {status === 'PAYMENT_PENDING' && selectedMethod && <div style={{ fontSize: 12, textAlign: 'center' }}>{selectedMethod.account_title || ''}{selectedMethod.account_number ? ` · ${selectedMethod.account_number}` : ''}{selectedMethod.instructions ? <div style={{ marginTop: 5 }}>{selectedMethod.instructions}</div> : null}</div>}
      {status === 'PAYMENT_PENDING' && <><p style={{ fontSize: 12, margin: '8px 0' }}>Once you have sent the money, tap the button below. The restaurant will confirm your payment.</p><button type="button" disabled={busy} onClick={claim} style={{ width: '100%', border: 0, borderRadius: 8, padding: 10, background: 'var(--brand-primary)', color: 'var(--brand-primary-text)', fontWeight: 800 }}>{busy ? 'Sending…' : "I've Sent the Payment"}</button></>}
      {status === 'PAYMENT_CLAIMED' && <div style={{ fontSize: 12, marginTop: 6 }}>Payment confirmation received. The restaurant is checking it now.</div>}
      {status === 'REJECTED' && <><div style={{ fontSize: 12, marginTop: 6, color: '#b91c1c' }}>Payment could not be confirmed. {payment.rejection_reason || 'Please contact the restaurant.'}</div><button type="button" disabled={busy} onClick={retryPayment} style={{ width: '100%', marginTop: 8, border: '1px solid var(--line)', borderRadius: 8, padding: 9, background: 'var(--paper)', color: 'var(--ink)', fontWeight: 800 }}>Retry Payment</button></>}
      {status === 'VERIFIED' && <div style={{ fontSize: 12, marginTop: 6, color: '#166534', fontWeight: 700 }}>Payment successful. The restaurant has verified it.</div>}

    </>}
    {isDelivery && <div style={{ marginTop: showPayment ? 12 : 0, paddingTop: showPayment ? 10 : 0, borderTop: showPayment ? '1px solid var(--line)' : 0 }}>
      <div style={{ fontWeight: 800, fontSize: 13 }}>Delivery verification</div>
      {pinActive ? <><div style={{ fontSize: 12, marginTop: 5 }}>Share this PIN with the rider after receiving your order.</div><div style={{ fontFamily: 'var(--mono)', fontSize: 30, letterSpacing: 7, fontWeight: 900, textAlign: 'center', padding: 10, background: 'var(--paper)', borderRadius: 9, marginTop: 8 }}>{deliveryPin.delivery_pin}</div><div style={{ fontSize: 11, textAlign: 'center', marginTop: 4 }}>Expires: {new Date(deliveryPin.expires_at).toLocaleString()}</div></> : <div style={{ fontSize: 12, marginTop: 5 }}>{deliveryPin?.pin_status === 'USED' ? 'Delivery PIN has been used.' : deliveryPin?.pin_status === 'EXPIRED' ? 'PIN expired. Please contact the restaurant.' : 'Your delivery PIN will appear here when the restaurant issues it.'}</div>}
    </div>}
    {message && <div role="status" style={{ fontSize: 12, marginTop: 8 }}>{message}</div>}
  </div>
}
