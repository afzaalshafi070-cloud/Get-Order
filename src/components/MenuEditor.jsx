import { useEffect, useState } from 'react'
import { supabase } from '../supabaseClient.js'
import { useMenuItems } from '../hooks/useMenuItems.js'
import { useDeals } from '../hooks/useDeals.js'
import { uploadImage } from '../utils/uploadImage.js'
import { useT } from '../i18n/useT.js'
import { LANGUAGES } from '../i18n/languages.js'
import { getMenuItemLimit, hasFeature } from '../utils/plans.js'
import UpgradeGate from './UpgradeGate.jsx'

const MOOD_OPTIONS = ['hungry', 'celebrating', 'chill', 'spicy', 'family', 'quick']

export default function MenuEditor({ sessionId, planInfo, onUpgrade }) {
  const { t } = useT()
  const { items, refresh } = useMenuItems(sessionId)
  const itemLimit = getMenuItemLimit(planInfo)
  const atItemLimit = Number.isFinite(itemLimit) && items.length >= itemLimit
  const canDeals = hasFeature(planInfo, 'deals')
  const canTranslate = hasFeature(planInfo, 'menu_translations')
  // Which item's translation panel is open, and which language it edits.
  const [trOpen, setTrOpen] = useState(null)
  const [trLang, setTrLang] = useState('ur')
  const { deals, refresh: refreshDeals } = useDeals(sessionId)
  const [draft, setDraft] = useState({ name: '', category: '', price: '' })

  // Casting: per-item cost, price and margin from the costing engine.
  // Staff-only RPC (checks is_staff_for_session). Hidden silently if the
  // costing migration has not been run yet.
  const [profitMap, setProfitMap] = useState({})
  useEffect(() => {
    if (!sessionId) return
    let cancelled = false
    supabase.rpc('get_menu_profit_overview', { p_session_id: sessionId }).then(({ data, error }) => {
      if (cancelled) return
      if (error) { setProfitMap({}); return }
      const map = {}
      ;(data || []).forEach(r => { map[r.menu_item_id] = r })
      setProfitMap(map)
    })
    return () => { cancelled = true }
  }, [sessionId, items])
  const [dealDraft, setDealDraft] = useState({
    name: '', description: '', price: '', original_price: '',
    valid_from: '', valid_until: '', mood_tags: '',
  })
  const [saving, setSaving] = useState(false)
  const [dealSaving, setDealSaving] = useState(false)
  const [section, setSection] = useState('menu') // menu | deals
  const [variantEditorItem, setVariantEditorItem] = useState(null)
  const [variantDrafts, setVariantDrafts] = useState([])
  const [variantSaving, setVariantSaving] = useState(false)
  const [variantError, setVariantError] = useState('')

  const categories = [...new Set(items.map(i => i.category))]

  const openVariantEditor = item => {
    setVariantEditorItem(item)
    setVariantError('')
    setVariantDrafts(item.variants?.length
      ? item.variants.map(v => ({ name: v.name || '', description: v.description || '', price: String(v.price ?? ''), recipe_multiplier: String(v.recipe_multiplier ?? 1), is_available: v.is_available !== false }))
      : [
          { name: 'Small', description: '', price: '', recipe_multiplier: '1', is_available: true },
          { name: 'Medium', description: '', price: '', recipe_multiplier: '1', is_available: true },
          { name: 'Large', description: '', price: '', recipe_multiplier: '1', is_available: true },
        ])
  }

  const saveVariants = async () => {
    if (!variantEditorItem) return
    const cleaned = variantDrafts.map(v => ({ name: String(v.name || '').trim(), description: String(v.description || '').trim(), price: v.price, recipe_multiplier: v.recipe_multiplier, is_available: v.is_available !== false }))
    if (cleaned.some(v => !v.name || v.name.length > 40 || v.description.length > 120 || v.price === '' || !Number.isFinite(Number(v.price)) || Number(v.price) < 0)) {
      setVariantError('Har size ka naam (40 characters tak), description (120 tak) aur valid price zaroori hai.'); return
    }
    if (cleaned.some(v => !Number.isFinite(Number(v.recipe_multiplier)) || Number(v.recipe_multiplier) <= 0 || Number(v.recipe_multiplier) > 20)) {
      setVariantError('Recipe multiplier 0 se zyada aur 20 ya kam hona chahiye.'); return
    }
    if (new Set(cleaned.map(v => v.name.toLowerCase())).size !== cleaned.length) {
      setVariantError('Size ke naam repeat nahi ho sakte.'); return
    }
    setVariantSaving(true); setVariantError('')
    const { error } = await supabase.rpc('staff_replace_menu_item_variants', {
      p_session_id: sessionId, p_menu_item_id: variantEditorItem.id,
      p_variants: cleaned.map(v => ({ ...v, price: Number(v.price), recipe_multiplier: Number(v.recipe_multiplier) })),
    })
    setVariantSaving(false)
    if (error) { console.error(error); setVariantError('Sizes save nahi huay. Database update ya staff permission check karein.'); return }
    await refresh(); setVariantEditorItem(null)
  }

  const removeVariants = async () => {
    if (!variantEditorItem) return
    setVariantSaving(true); setVariantError('')
    const { error } = await supabase.rpc('staff_replace_menu_item_variants', { p_session_id: sessionId, p_menu_item_id: variantEditorItem.id, p_variants: [] })
    setVariantSaving(false)
    if (error) { setVariantError('Single-price mode restore nahi ho saka.'); return }
    await refresh(); setVariantEditorItem(null)
  }

  const addItem = async (e) => {
    e.preventDefault()
    if (atItemLimit) return
    if (!draft.name.trim() || !draft.category.trim() || draft.price === '') return
    setSaving(true)
    const { error } = await supabase.from('menu_items').insert({
      session_id: sessionId, category: draft.category.trim(), name: draft.name.trim(),
      price: Number(draft.price), sort_order: items.length,
    })
    setSaving(false)
    if (error) { console.error(error); alert('Menu item save nahi hua. Dobara koshish karein.'); return }
    setDraft(d => ({ name: '', category: d.category, price: '' }))
    refresh()
  }

  const updateItem = async (id, patch) => {
    const { error } = await supabase.from('menu_items').update(patch).eq('id', id)
    if (error) { console.error(error); alert('Menu item update nahi hua. Changes dobara check karein.'); return false }
    await refresh()
    return true
  }

  // Saves one translated name. Empty value removes that language.
  const saveTranslation = async (item, code, value) => {
    const clean = String(value || '').trim()
    const current = item.translations && typeof item.translations === 'object' ? item.translations : {}
    const next = { ...current }
    if (clean) next[code] = { name: clean }
    else delete next[code]
    if (JSON.stringify(next) === JSON.stringify(current)) return
    await updateItem(item.id, { translations: next })
  }

  const deleteItem = async (id) => {
    const { error } = await supabase.from('menu_items').delete().eq('id', id)
    if (error) { console.error(error); alert('Menu item delete nahi hua.'); return }
    refresh()
  }

  const uploadPhoto = async (item, file) => {
    const ext = file.name.split('.').pop()
    const path = `${sessionId}/${item.id}-${Date.now()}.${ext}`
    try {
      const url = await uploadImage('menu-photos', path, file)
      await updateItem(item.id, { photo_url: url })
    } catch (err) {
      console.error(err)
      alert('Photo upload nahi ho saka. Dobara koshish karein.')
    }
  }

  const addDeal = async (e) => {
    e.preventDefault()
    if (!dealDraft.name.trim() || !dealDraft.description.trim() || dealDraft.price === '') return
    setDealSaving(true)
    const { error } = await supabase.from('deals').insert({
      session_id: sessionId,
      name: dealDraft.name.trim(),
      description: dealDraft.description.trim(),
      price: Number(dealDraft.price),
      original_price: dealDraft.original_price !== '' ? Number(dealDraft.original_price) : null,
      valid_from: dealDraft.valid_from || null,
      valid_until: dealDraft.valid_until || null,
      mood_tags: dealDraft.mood_tags || '',
      sort_order: deals.length,
      is_active: true,
    })
    setDealSaving(false)
    if (error) {
      console.error(error)
      alert('Deal save nahi hui. Pehle Supabase mein deals table banaein (SQL diya gaya hai).')
      return
    }
    setDealDraft({
      name: '', description: '', price: '', original_price: '',
      valid_from: '', valid_until: '', mood_tags: '',
    })
    refreshDeals()
  }

  const updateDeal = async (id, patch) => {
    const { error } = await supabase.from('deals').update(patch).eq('id', id)
    if (error) { console.error(error); alert('Deal update nahi hui.'); return false }
    await refreshDeals()
    return true
  }

  const deleteDeal = async (id) => {
    const { error } = await supabase.from('deals').delete().eq('id', id)
    if (error) { console.error(error); alert('Deal delete nahi hui.'); return }
    refreshDeals()
  }

  const uploadDealPhoto = async (deal, file) => {
    const ext = file.name.split('.').pop()
    const path = `${sessionId}/deal-${deal.id}-${Date.now()}.${ext}`
    try {
      const url = await uploadImage('menu-photos', path, file)
      await updateDeal(deal.id, { photo_url: url })
    } catch (err) {
      console.error(err)
      alert('Photo upload nahi ho saka.')
    }
  }

  const grouped = items.reduce((map, item) => {
    map[item.category] = map[item.category] || []
    map[item.category].push(item)
    return map
  }, {})

  return (
    <div style={{ padding: 16 }}>
      {/* Sub-tabs: Menu | Deals */}
      <div style={{ display: 'flex', gap: 8, marginBottom: 16 }}>
        <button type="button" onClick={() => setSection('menu')} style={subTabStyle(section === 'menu')}>
          {t('me_items_tab')}
        </button>
        <button type="button" onClick={() => setSection('deals')} style={subTabStyle(section === 'deals')}>
          {t('me_deals_tab')}
        </button>
      </div>

      {section === 'deals' ? (
        !canDeals ? (
          <UpgradeGate featureKey="deals" onUpgrade={onUpgrade} />
        ) : (
        <>
          <form onSubmit={addDeal} style={formBox}>
            <input
              placeholder="Deal name (e.g. Family Deal)"
              value={dealDraft.name}
              onChange={e => setDealDraft(d => ({ ...d, name: e.target.value }))}
              style={{ ...inputStyle, flex: '2 1 160px' }}
            />
            <input
              placeholder="Items (e.g. 1.5L Drink + Small Biryani + Raita + Salad)"
              value={dealDraft.description}
              onChange={e => setDealDraft(d => ({ ...d, description: e.target.value }))}
              style={{ ...inputStyle, flex: '3 1 220px' }}
            />
            <input
              placeholder="Price"
              type="number"
              value={dealDraft.price}
              onChange={e => setDealDraft(d => ({ ...d, price: e.target.value }))}
              style={{ ...inputStyle, width: 90 }}
            />
            <input
              placeholder="Old price (optional)"
              type="number"
              value={dealDraft.original_price}
              onChange={e => setDealDraft(d => ({ ...d, original_price: e.target.value }))}
              style={{ ...inputStyle, width: 110 }}
            />
            <input
              type="date"
              title="Valid from"
              value={dealDraft.valid_from}
              onChange={e => setDealDraft(d => ({ ...d, valid_from: e.target.value }))}
              style={{ ...inputStyle, width: 140 }}
            />
            <input
              type="date"
              title="Valid until"
              value={dealDraft.valid_until}
              onChange={e => setDealDraft(d => ({ ...d, valid_until: e.target.value }))}
              style={{ ...inputStyle, width: 140 }}
            />
            <select
              value={dealDraft.mood_tags}
              onChange={e => setDealDraft(d => ({ ...d, mood_tags: e.target.value }))}
              style={{ ...inputStyle, width: 140 }}
            >
              <option value="">Any mood</option>
              {MOOD_OPTIONS.map(m => (
                <option key={m} value={m}>{m}</option>
              ))}
            </select>
            <button type="submit" disabled={dealSaving} style={primaryBtn}>
              {dealSaving ? 'Saving…' : '+ Add Deal'}
            </button>
          </form>

          {deals.length === 0 && (
            <div style={{ textAlign: 'center', color: '#9a9284', padding: '24px 0' }}>
              Abhi koi deal nahi. Upar se Family Deal / Combo add karein.
            </div>
          )}

          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            {deals.map(deal => (
              <div key={deal.id} style={rowBox}>
                <label style={{ cursor: 'pointer', flex: '0 0 auto' }}>
                  {deal.photo_url
                    ? <img src={deal.photo_url} alt="" style={{ width: 48, height: 48, borderRadius: 8, objectFit: 'cover' }} />
                    : <div style={photoPlaceholder}>📷</div>}
                  <input type="file" accept="image/*" style={{ display: 'none' }}
                    onChange={e => e.target.files?.[0] && uploadDealPhoto(deal, e.target.files[0])} />
                </label>

                <div style={{ flex: 1, minWidth: 160 }}>
                  <input
                    defaultValue={deal.name}
                    onBlur={e => e.target.value.trim() && e.target.value !== deal.name && updateDeal(deal.id, { name: e.target.value.trim() })}
                    style={{ ...inputStyle, width: '100%', marginBottom: 4, fontWeight: 700 }}
                  />
                  <input
                    defaultValue={deal.description}
                    onBlur={e => e.target.value !== (deal.description || '') && updateDeal(deal.id, { description: e.target.value.trim() })}
                    style={{ ...inputStyle, width: '100%', fontSize: 12 }}
                  />
                </div>

                <input
                  defaultValue={deal.price}
                  type="number"
                  onBlur={e => Number(e.target.value) !== Number(deal.price) && updateDeal(deal.id, { price: Number(e.target.value) })}
                  style={{ ...inputStyle, width: 85 }}
                />

                <button
                  type="button"
                  onClick={() => updateDeal(deal.id, { is_active: !deal.is_active })}
                  style={{
                    border: 'none', borderRadius: 8, padding: '7px 12px', fontSize: 12, fontWeight: 700,
                    background: deal.is_active ? 'var(--sage)' : 'var(--clay)', color: '#fff',
                  }}
                >
                  {deal.is_active ? 'Active' : 'Off'}
                </button>

                <button
                  type="button"
                  onClick={() => { if (confirm(`"${deal.name}" delete?`)) deleteDeal(deal.id) }}
                  style={{ border: 'none', background: 'transparent', color: 'var(--clay)', fontSize: 18 }}
                >
                  🗑️
                </button>
              </div>
            ))}
          </div>
        </>
        )
      ) : (
        <>
          {atItemLimit && (
            <div style={{ marginBottom: 16 }}>
              <UpgradeGate featureKey="unlimited_menu" compact onUpgrade={onUpgrade} />
            </div>
          )}
          <form onSubmit={addItem} style={formBox}>
            <input
              placeholder={t('me_category_ph')}
              value={draft.category}
              onChange={e => setDraft(d => ({ ...d, category: e.target.value }))}
              list="category-list"
              style={{ ...inputStyle, flex: '1 1 140px' }}
            />
            <datalist id="category-list">
              {categories.map(c => <option key={c} value={c} />)}
            </datalist>
            <input
              placeholder={t('me_name_ph')}
              value={draft.name}
              onChange={e => setDraft(d => ({ ...d, name: e.target.value }))}
              style={{ ...inputStyle, flex: '2 1 160px' }}
            />
            <input
              placeholder={t('me_price_ph')}
              type="number"
              value={draft.price}
              onChange={e => setDraft(d => ({ ...d, price: e.target.value }))}
              style={{ ...inputStyle, width: 90 }}
            />
            <button type="submit" disabled={saving} style={primaryBtn}>
              {saving ? t('me_adding') : t('me_add_item')}
            </button>
          </form>

          {items.length === 0 && (
            <div style={{ textAlign: 'center', color: '#9a9284', padding: '30px 0' }}>
              {t('me_no_items')}
            </div>
          )}

          {Object.entries(grouped).map(([category, catItems]) => (
            <div key={category} style={{ marginBottom: 22 }}>
              <h3 style={{ fontFamily: 'var(--display)', fontSize: 17, margin: '0 0 10px' }}>{category}</h3>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                {catItems.map(item => (
                  <div key={item.id} style={rowBox}>
                    <label style={{ cursor: 'pointer', flex: '0 0 auto' }}>
                      {item.photo_url
                        ? <img src={item.photo_url} alt="" style={{ width: 42, height: 42, borderRadius: 8, objectFit: 'cover' }} />
                        : <div style={photoPlaceholder}>📷</div>}
                      <input type="file" accept="image/*" style={{ display: 'none' }}
                        onChange={e => e.target.files?.[0] && uploadPhoto(item, e.target.files[0])} />
                    </label>

                    <input
                      defaultValue={item.name}
                      onBlur={e => e.target.value.trim() && e.target.value !== item.name && updateItem(item.id, { name: e.target.value.trim() })}
                      style={{ ...inputStyle, flex: '1 1 140px' }}
                    />
                    <input
                      defaultValue={item.price}
                      type="number"
                      disabled={item.variants?.length > 0}
                      title={item.variants?.length ? 'Fallback price is ignored while size options are enabled' : 'Menu item price'}
                      onBlur={e => Number(e.target.value) !== Number(item.price) && updateItem(item.id, { price: Number(e.target.value) })}
                      style={{ ...inputStyle, width: 85, opacity: item.variants?.length ? 0.55 : 1 }}
                    />
                    <input
                      defaultValue={item.badge || ''}
                      placeholder={t('me_badge_ph')}
                      onBlur={e => e.target.value !== (item.badge || '') && updateItem(item.id, { badge: e.target.value.trim() || null })}
                      style={{ ...inputStyle, width: 150 }}
                    />

                    <input
                      defaultValue={item.stock_quantity ?? ''}
                      type="number"
                      min={0}
                      placeholder={t('me_stock_ph')}
                      onBlur={e => {
                        const raw = e.target.value.trim()
                        const next = raw === '' ? null : Math.max(0, parseInt(raw, 10) || 0)
                        if (next !== (item.stock_quantity ?? null)) updateItem(item.id, { stock_quantity: next })
                      }}
                      style={{ ...inputStyle, width: 150 }}
                    />

                    <button type="button" onClick={() => openVariantEditor(item)}
                      style={{ border: '1px solid var(--line)', borderRadius: 8, padding: '7px 12px', fontSize: 12, fontWeight: 700, background: 'var(--surface-elevated, #fff)', color: 'var(--ink)', cursor: 'pointer' }}>
                      {item.variants?.length ? 'Sizes (' + item.variants.length + ')' : 'Add sizes'}
                    </button>

                    {canTranslate ? (
                      <button
                        type="button"
                        onClick={() => setTrOpen(trOpen === item.id ? null : item.id)}
                        style={{
                          border: '1px solid var(--line)', borderRadius: 8, padding: '7px 12px', fontSize: 12, fontWeight: 700,
                          background: trOpen === item.id ? 'var(--brand-primary)' : 'var(--surface-elevated, #fff)',
                          color: trOpen === item.id ? 'var(--brand-primary-text)' : 'var(--ink)', cursor: 'pointer',
                        }}
                      >
                        {t('me_translate')}{item.translations && Object.keys(item.translations).length > 0 ? ` (${Object.keys(item.translations).length})` : ''}
                      </button>
                    ) : (
                      <button
                        type="button"
                        onClick={onUpgrade}
                        title="Available on Growth & Pro plans"
                        style={{
                          border: '1px dashed var(--line)', borderRadius: 8, padding: '7px 12px', fontSize: 11, fontWeight: 700,
                          background: 'var(--paper-dim)', color: 'var(--text-muted)', cursor: 'pointer',
                        }}
                      >
                        🔒 {t('me_translate')}
                      </button>
                    )}

                    {item.variants?.length
                      ? <span title="Profit is based on the selected size recipe multiplier and price" style={{ fontSize: 10, color: 'var(--text-muted)', whiteSpace: 'nowrap' }}>Size costing uses multiplier</span>
                      : <ProfitChip profit={profitMap[item.id]} />}

                    <button
                      type="button"
                      onClick={() => updateItem(item.id, { is_available: !item.is_available })}
                      style={{
                        border: 'none', borderRadius: 8, padding: '7px 12px', fontSize: 12, fontWeight: 700,
                        background: item.is_available ? 'var(--sage)' : 'var(--clay)', color: '#fff',
                      }}
                    >
                      {item.is_available ? t('me_available') : t('me_sold_out')}
                    </button>

                    <button
                      type="button"
                      onClick={() => { if (confirm(t('me_delete_confirm', { name: item.name }))) deleteItem(item.id) }}
                      aria-label={t('me_delete_aria', { name: item.name })}
                      style={{ border: 'none', background: 'transparent', color: 'var(--clay)', fontSize: 18 }}
                    >
                      🗑️
                    </button>

                    {trOpen === item.id && (
                      <div style={{
                        flex: '1 1 100%', display: 'flex', gap: 8, alignItems: 'center', flexWrap: 'wrap',
                        background: 'var(--paper-dim)', borderRadius: 10, padding: 10,
                      }}>
                        <select
                          value={trLang}
                          onChange={e => setTrLang(e.target.value)}
                          aria-label={t('me_tr_lang')}
                          style={{ ...inputStyle, width: 170 }}
                        >
                          {LANGUAGES.filter(l => l.code !== 'en').map(l => (
                            <option key={l.code} value={l.code}>{l.name} ({l.code})</option>
                          ))}
                        </select>
                        <input
                          key={`${item.id}-${trLang}`}
                          defaultValue={item.translations?.[trLang]?.name || ''}
                          placeholder={t('me_tr_name_ph')}
                          dir={LANGUAGES.find(l => l.code === trLang)?.dir || 'ltr'}
                          onBlur={e => saveTranslation(item, trLang, e.target.value)}
                          style={{ ...inputStyle, flex: '1 1 220px' }}
                        />
                        <span style={{ fontSize: 12, color: 'var(--text-muted)', flex: '1 1 100%' }}>{t('me_tr_hint')}</span>
                      </div>
                    )}
                  </div>
                ))}
              </div>
            </div>
          ))}
        </>
      )}

      {variantEditorItem && (
        <VariantEditorModal item={variantEditorItem} variants={variantDrafts} setVariants={setVariantDrafts}
          saving={variantSaving} error={variantError} onSave={saveVariants} onRemoveAll={removeVariants}
          onClose={() => { if (!variantSaving) setVariantEditorItem(null) }} />
      )}
    </div>
  )
}

function VariantEditorModal({ item, variants, setVariants, saving, error, onSave, onRemoveAll, onClose }) {
  const field = { border: '1px solid var(--line)', borderRadius: 8, padding: '8px 10px', fontSize: 13, minWidth: 0, width: '100%', boxSizing: 'border-box', background: 'var(--paper)', color: 'var(--ink)' }
  const update = (index, patch) => setVariants(rows => rows.map((row, i) => i === index ? { ...row, ...patch } : row))
  return (
    <div role="dialog" aria-modal="true" aria-label="Menu item sizes" onMouseDown={e => { if (e.target === e.currentTarget && !saving) onClose() }} style={{ position: 'fixed', inset: 0, zIndex: 100, background: 'rgba(0,0,0,.55)', display: 'grid', placeItems: 'center', padding: 16 }}>
      <div style={{ width: 'min(100%, 560px)', maxHeight: '85vh', overflowY: 'auto', background: 'var(--surface-elevated, #fff)', color: 'var(--ink)', border: '1px solid var(--line)', borderRadius: 16, padding: 18, boxShadow: '0 20px 60px rgba(0,0,0,.25)' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
          <div><div style={{ fontSize: 11, color: 'var(--text-muted)' }}>SIZE OPTIONS</div><h3 style={{ margin: '3px 0 0', fontSize: 19 }}>{item.name}</h3></div>
          <button type="button" onClick={onClose} disabled={saving} aria-label="Close" style={{ border: 0, background: 'var(--paper-dim)', borderRadius: 999, width: 34, height: 34 }}>✕</button>
        </div>
        <p style={{ fontSize: 12, color: 'var(--text-muted)', lineHeight: 1.5 }}>Small, Medium, Large ya apne custom options add karein. Har size ki price server par verify hogi. Recipe multiplier current recipe ke muqable mein ingredients ki quantity batata hai.</p>
        <div style={{ display: 'grid', gap: 9 }}>
          {variants.map((v, index) => (
            <div key={index} style={{ padding: 10, border: '1px solid var(--line)', borderRadius: 10, display: 'grid', gridTemplateColumns: '1fr 110px', gap: 8 }}>
              <input aria-label="Size name" value={v.name} onChange={e => update(index, { name: e.target.value })} placeholder="e.g. Small" maxLength={40} style={field} />
              <input aria-label="Price" type="number" min="0" step="0.01" value={v.price} onChange={e => update(index, { price: e.target.value })} placeholder="Price" style={field} />
              <input aria-label="Size description" value={v.description} onChange={e => update(index, { description: e.target.value })} placeholder="Description / inches (optional)" maxLength={120} style={{ ...field, gridColumn: '1 / -1' }} />
              <label style={{ gridColumn: '1 / -1', display: 'flex', gap: 8, alignItems: 'center', fontSize: 12 }}>
                Recipe multiplier
                <input aria-label="Recipe multiplier" type="number" min="0.01" max="20" step="0.01" value={v.recipe_multiplier} onChange={e => update(index, { recipe_multiplier: e.target.value })} style={{ ...field, width: 105 }} />
                <span style={{ color: 'var(--text-muted)' }}>e.g. 1.00, 1.50</span>
              </label>
              <label style={{ gridColumn: '1 / -1', display: 'flex', alignItems: 'center', gap: 7, fontSize: 12 }}>
                <input type="checkbox" checked={v.is_available !== false} onChange={e => update(index, { is_available: e.target.checked })} /> Available to customers
              </label>
              <button type="button" onClick={() => setVariants(rows => rows.filter((_, i) => i !== index))} style={{ gridColumn: '1 / -1', justifySelf: 'end', border: 0, background: 'transparent', color: 'var(--clay)', fontSize: 12 }}>Remove size</button>
            </div>
          ))}
        </div>
        <button type="button" onClick={() => setVariants(rows => [...rows, { name: '', description: '', price: '', recipe_multiplier: '1', is_available: true }])} disabled={variants.length >= 12 || saving} style={{ marginTop: 10, border: '1px dashed var(--brand-primary)', borderRadius: 8, padding: '9px 12px', background: 'transparent', color: 'var(--ink)', fontWeight: 700 }}>+ Add another size</button>
        {error && <div role="alert" style={{ color: 'var(--clay)', fontSize: 12, marginTop: 10 }}>{error}</div>}
        <div style={{ display: 'flex', gap: 8, marginTop: 16, flexWrap: 'wrap' }}>
          <button type="button" onClick={onRemoveAll} disabled={saving} style={{ flex: 1, border: '1px solid var(--line)', borderRadius: 9, padding: 11, background: 'var(--paper)', color: 'var(--ink)', fontWeight: 700 }}>Use single price</button>
          <button type="button" onClick={onSave} disabled={saving || variants.length === 0} style={{ flex: 1, border: 0, borderRadius: 9, padding: 11, background: 'var(--brand-primary)', color: 'var(--brand-primary-text)', fontWeight: 800 }}>{saving ? 'Saving…' : 'Save sizes'}</button>
        </div>
      </div>
    </div>
  )
}

const inputStyle = { border: '1px solid var(--line)', borderRadius: 8, padding: '8px 10px', fontSize: 14 }
const formBox = {
  display: 'flex', gap: 8, flexWrap: 'wrap', alignItems: 'center',
  background: 'var(--surface-elevated, #fff)', border: '1px solid var(--line)', borderRadius: 'var(--radius)',
  padding: 14, marginBottom: 20,
}
const rowBox = {
  display: 'flex', alignItems: 'center', gap: 10, background: 'var(--surface-elevated, #fff)',
  border: '1px solid var(--line)', borderRadius: 'var(--radius)', padding: 10, flexWrap: 'wrap',
}
const photoPlaceholder = {
  width: 42, height: 42, borderRadius: 8, background: 'var(--paper-dim)',
  display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 16,
}
const primaryBtn = {
  background: 'var(--brand-primary)', color: 'var(--brand-primary-text)', border: 'none',
  borderRadius: 8, padding: '10px 18px', fontWeight: 700, fontSize: 13,
}
function subTabStyle(active) {
  return {
    borderRadius: 999, padding: '8px 16px', fontWeight: 700, fontSize: 13,
    background: active ? 'var(--brand-primary)' : '#fff',
    color: active ? 'var(--brand-primary-text)' : 'var(--ink)',
    border: active ? 'none' : '1px solid var(--line)',
    cursor: 'pointer',
  }
}

const PROFIT_STYLE = {
  HEALTHY: { label: 'Healthy', color: '#2f7a4f', bg: '#e3f1e8' },
  LOW: { label: 'Low margin', color: '#8a5200', bg: '#fbeed6' },
  LOSS: { label: 'Loss', color: '#9a3320', bg: '#f8e1da' },
  NO_RECIPE: { label: 'No recipe', color: '#5a5346', bg: '#efe9dc' },
}

/** ProfitChip — cost (recipe COGS + overhead share per plate), price and margin. */
function ProfitChip({ profit }) {
  if (!profit) return null
  const st = PROFIT_STYLE[profit.profit_status] || PROFIT_STYLE.NO_RECIPE
  const price = Number(profit.selling_price) || 0
  const cost = (Number(profit.cogs) || 0) + (Number(profit.overhead_share) || 0)
  return (
    <div
      title="Cost = recipe ingredients + overhead share per plate"
      style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', fontSize: 12, color: 'var(--ink)' }}
    >
      <span style={{ fontFamily: 'var(--mono)' }}>
        {profit.has_recipe
          ? `Cost PKR ${cost.toFixed(0)} · Price PKR ${price.toFixed(0)}`
          : 'Cost: add recipe in Costing'}
      </span>
      {profit.has_recipe && (
        <span style={{ fontFamily: 'var(--mono)', fontWeight: 700 }}>
          Margin {Number(profit.margin_percent || 0).toFixed(1)}%
        </span>
      )}
      <span style={{ background: st.bg, color: st.color, borderRadius: 999, padding: '2px 8px', fontSize: 11, fontWeight: 700 }}>
        {st.label}
      </span>
    </div>
  )
}
