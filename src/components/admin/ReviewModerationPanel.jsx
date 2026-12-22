import { useCallback, useEffect, useState } from 'react'
import { supabase } from '../../supabaseClient.js'
import { ensureAnonymousAuth } from '../../utils/auth.js'
import { Button, Card, Badge, EmptyState } from '../ui/index.js'
import { PageHead } from './AdminUi.jsx'

export default function ReviewModerationPanel({ adminKey }) {
  const [rows, setRows] = useState([])
  const [filter, setFilter] = useState('pending')
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState('')

  const load = useCallback(async () => {
    setBusy(true); setMessage('')
    try {
      await ensureAnonymousAuth()
      const { data, error } = await supabase.rpc('admin_list_restaurant_reviews', { p_admin_key: adminKey, p_status: filter })
      if (error) throw error
      setRows(Array.isArray(data) ? data : [])
    } catch (e) { setMessage(e.message || 'Reviews load nahi ho sake.'); setRows([]) }
    finally { setBusy(false) }
  }, [adminKey, filter])

  useEffect(() => { load() }, [load])

  const moderate = async (id, action) => {
    setBusy(true); setMessage('')
    try {
      const { error } = await supabase.rpc('admin_moderate_restaurant_review', { p_admin_key: adminKey, p_review_id: id, p_action: action })
      if (error) throw error
      setMessage(action === 'approve' ? 'Review approved and public ho gaya.' : 'Review rejected.')
      await load()
    } catch (e) { setMessage(e.message || 'Review update nahi ho saka.') }
    finally { setBusy(false) }
  }

  return <div className="adm-stack">
    <PageHead title="Restaurant reviews" subtitle="Customer reviews approve karein. Approved reviews restaurant customer portal mein nazar aayenge." />
    <div className="adm-btn-row">
      {['pending','approved','rejected',''].map(status => <Button key={status || 'all'} size="sm" variant={filter === status ? 'primary' : 'secondary'} onClick={() => setFilter(status)}>{status || 'All'}</Button>)}
      <Button size="sm" variant="ghost" onClick={load} disabled={busy}>Refresh</Button>
    </div>
    {message && <div className="adm-card-lead" role="status">{message}</div>}
    {rows.length === 0 ? <EmptyState icon="☆" title={busy ? 'Loading reviews…' : 'No reviews found'} description="New customer reviews yahan show honge." /> : <div className="adm-stack">
      {rows.map(row => <Card key={row.id}>
        <div style={{ display:'flex', justifyContent:'space-between', gap:12, alignItems:'flex-start', flexWrap:'wrap' }}>
          <div><strong>{row.restaurant_name}</strong><div style={{ fontSize:12, color:'var(--adm-muted, #64748b)', marginTop:3 }}>{row.display_name} · {new Date(row.created_at).toLocaleString()}</div></div>
          <Badge>{row.status}</Badge>
        </div>
        <div style={{ color:'#d99a00', fontSize:18, marginTop:8 }}>{'★'.repeat(row.stars)}{'☆'.repeat(5-row.stars)}</div>
        {row.review_text && <p style={{ lineHeight:1.5, margin:'8px 0' }}>{row.review_text}</p>}
        <div style={{ fontSize:11, opacity:.7 }}>Order: {row.order_id}</div>
        {row.status === 'pending' && <div className="adm-btn-row" style={{ marginTop:12 }}>
          <Button size="sm" variant="success" disabled={busy} onClick={() => moderate(row.id,'approve')}>Approve</Button>
          <Button size="sm" variant="danger" disabled={busy} onClick={() => moderate(row.id,'reject')}>Reject</Button>
        </div>}
      </Card>)}
    </div>}
  </div>
}
