import { useEffect, useState } from 'react'
import { locationLabel } from '../utils/locationLabel.js'

const laneConfig = [
  { id: 'pending', title: 'New orders', hint: 'Waiting for kitchen acceptance' },
  { id: 'cooking', title: 'Preparing', hint: 'Currently being prepared' },
  { id: 'served', title: 'Served / completed', hint: 'No longer needs kitchen action' },
]

function elapsedLabel(createdAt, now) {
  const seconds = Math.max(0, Math.floor((now - new Date(createdAt).getTime()) / 1000))
  const minutes = Math.floor(seconds / 60)
  return minutes < 1 ? 'Just now' : minutes < 60 ? `${minutes} min ago` : `${Math.floor(minutes / 60)}h ${minutes % 60}m ago`
}

function KitchenOrder({ order, onAccept, onServe, now }) {
  const [minutes, setMinutes] = useState('10')
  const isDelivery = order.fulfillment === 'delivery'
  const location = isDelivery ? 'DELIVERY' : order.fulfillment === 'takeaway' ? 'TAKEAWAY' : locationLabel(order.table_id)

  return (
    <article style={{ background: 'var(--surface)', color: 'var(--ink)', border: '1px solid var(--line)', borderRadius: 14, padding: 16, display: 'flex', flexDirection: 'column', gap: 10, boxShadow: '0 3px 14px rgba(0,0,0,.05)' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', gap: 8, alignItems: 'center', flexWrap: 'wrap' }}>
        <strong style={{ fontSize: 17 }}>{location}</strong>
        <span style={{ fontSize: 12, color: 'var(--muted)' }}>{elapsedLabel(order.created_at, now)}</span>
      </div>
      {order.customer_name && <div style={{ fontSize: 12, color: 'var(--muted)' }}>{order.customer_name}</div>}
      <div style={{ borderTop: '1px dashed var(--line)', borderBottom: '1px dashed var(--line)', padding: '10px 0', display: 'grid', gap: 8 }}>
        {(order.items || []).map((item, index) => (
          <div key={index} style={{ display: 'flex', gap: 10, alignItems: 'flex-start', fontSize: 16, lineHeight: 1.35 }}>
            <strong style={{ minWidth: 34, fontSize: 18 }}>{item.qty}×</strong>
            <span style={{ fontWeight: 650 }}>{item.name}{item.variant_name ? ' · ' + item.variant_name : ''}</span>
          </div>
        ))}
      </div>
      {order.note && <div style={{ padding: 9, borderRadius: 8, background: 'var(--paper-dim)', fontSize: 13 }}><strong>Note:</strong> {order.note}</div>}
      {isDelivery && <div style={{ fontSize: 12, color: 'var(--muted)' }}>Delivery completion and customer PIN verification remain in the Rider App.</div>}
      {order.status === 'pending' && (
        <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
          <label style={{ fontSize: 12, color: 'var(--muted)' }}>Prep min</label>
          <input type="number" min="1" max="240" value={minutes} onChange={event => setMinutes(event.target.value)} style={{ width: 72, padding: 9, border: '1px solid var(--line)', borderRadius: 8, background: 'var(--paper)', color: 'var(--ink)' }} />
          <button type="button" onClick={() => onAccept(order, minutes)} style={{ flex: 1, padding: 11, border: 0, borderRadius: 9, background: 'var(--sage)', color: '#fff', fontWeight: 800 }}>Start preparing</button>
        </div>
      )}
      {order.status === 'cooking' && !isDelivery && (
        <button type="button" onClick={() => onServe(order)} style={{ padding: 11, border: 0, borderRadius: 9, background: 'var(--brand-primary)', color: 'var(--brand-primary-text)', fontWeight: 800 }}>Mark served</button>
      )}
      {order.status === 'cooking' && isDelivery && (
        <div style={{ padding: 9, borderRadius: 8, background: 'var(--paper-dim)', fontSize: 12 }}>Preparing / awaiting rider workflow</div>
      )}
      {order.status === 'served' && <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--sage)' }}>Kitchen action complete</div>}
    </article>
  )
}

export default function KitchenDisplay({ orders = [], onAccept, onServe, isConnected = false, connectionError = null }) {
  const [now, setNow] = useState(Date.now())

  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 30000)
    return () => clearInterval(timer)
  }, [])

  const kitchenOrders = orders.filter(order => order.status !== 'cancelled')
  const deliveryCount = kitchenOrders.filter(order => order.fulfillment === 'delivery').length

  return (
    <section style={{ padding: 16, minWidth: 0 }}>
      <header style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 12, flexWrap: 'wrap', marginBottom: 16 }}>
        <div>
          <h2 style={{ margin: 0, fontSize: 20, fontWeight: 850 }}>Kitchen View</h2>
          <p style={{ margin: '4px 0 0', fontSize: 12, color: 'var(--muted)' }}>Live kitchen queue. Existing order statuses and permissions are reused.</p>
        </div>
        <div role="status" style={{ padding: '7px 11px', borderRadius: 99, fontSize: 12, fontWeight: 750, background: isConnected ? '#dcfce7' : '#fef3c7', color: isConnected ? '#166534' : '#92400e' }}>
          {isConnected ? '● Live connection' : '● Reconnecting / offline'}
        </div>
      </header>
      {connectionError && <div role="alert" style={{ padding: 10, borderRadius: 8, background: '#fef2f2', color: '#991b1b', marginBottom: 12, fontSize: 13 }}>{connectionError}</div>}
      {deliveryCount > 0 && <div style={{ padding: 10, borderRadius: 9, background: 'var(--paper-dim)', border: '1px solid var(--line)', marginBottom: 12, fontSize: 12 }}>Delivery orders: {deliveryCount}. Rider handoff and customer PIN completion must be completed in the Rider App.</div>}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 280px), 1fr))', gap: 12, alignItems: 'start' }}>
        {laneConfig.map(lane => {
          const laneOrders = kitchenOrders.filter(order => order.status === lane.id)
          return (
            <section key={lane.id} aria-label={lane.title} style={{ minWidth: 0, border: '1px solid var(--line)', borderRadius: 13, background: 'var(--paper-dim)', padding: 10 }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8, padding: '4px 4px 12px' }}>
                <div>
                  <h3 style={{ margin: 0, fontSize: 15, fontWeight: 850 }}>{lane.title}</h3>
                  <div style={{ marginTop: 3, fontSize: 11, color: 'var(--muted)' }}>{lane.hint}</div>
                </div>
                <strong style={{ minWidth: 28, height: 28, display: 'grid', placeItems: 'center', borderRadius: 99, background: 'var(--surface)', border: '1px solid var(--line)', fontSize: 13 }}>{laneOrders.length}</strong>
              </div>
              <div style={{ display: 'grid', gap: 10 }}>
                {laneOrders.length === 0 ? <div style={{ textAlign: 'center', padding: '24px 8px', color: 'var(--muted)', fontSize: 12 }}>No orders</div> : laneOrders.map(order => (
                  <KitchenOrder key={order.id} order={order} onAccept={onAccept} onServe={onServe} now={now} />
                ))}
              </div>
            </section>
          )
        })}
      </div>
      <p style={{ margin: '12px 2px 0', fontSize: 11, color: 'var(--muted)' }}>This is the first-stage kitchen view, not a full station-routed KDS. Served orders follow the existing Counter workflow.</p>
    </section>
  )
}
