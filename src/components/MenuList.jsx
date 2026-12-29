import { useEffect, useMemo, useRef, useState } from 'react'
import { motion, AnimatePresence } from 'framer-motion'
import { useT } from '../i18n/useT.js'
import { itemName } from '../utils/itemText.js'

const EASE = [0.16, 1, 0.3, 1]
const SPRING_PRESS = { type: 'spring', stiffness: 600, damping: 28 }
const RING = '0 0 0 2px var(--brand-primary)'
const SOFT = '0 1px 3px rgba(0,0,0,0.06)'
const SOFT_HOVER = '0 14px 26px -10px rgba(32,29,26,0.22)'
const RING_SHADOW = `${RING}, ${SOFT}`
const RING_HOVER = `${RING}, ${SOFT_HOVER}`

// Card: staggered entrance, lift on hover. Image zoom is a child variant that
// inherits the parent's 'hover' state.
const cardVariants = {
  hidden: { opacity: 0, y: 16 },
  show: ({ index, ring }) => ({
    opacity: 1,
    y: 0,
    boxShadow: ring ? RING_SHADOW : SOFT,
    transition: { delay: Math.min(index, 11) * 0.05, duration: 0.35, ease: EASE },
  }),
  hover: ({ ring }) => ({
    y: -4,
    boxShadow: ring ? RING_HOVER : SOFT_HOVER,
    transition: { type: 'spring', stiffness: 380, damping: 30 },
  }),
}
const imageVariants = {
  hover: { scale: 1.05, transition: { duration: 0.45, ease: EASE } },
}

export default function MenuList({ items, deals = [], mood = null, cart, onAdd, onRemove }) {
  const { t } = useT()
  const [activeCategory, setActiveCategory] = useState('All')
  const [selectedItem, setSelectedItem] = useState(null)

  const categories = useMemo(() => {
    const cats = [...new Set((items || []).map(i => i.category))]
    if (deals.length > 0) return ['All', 'Deals', ...cats]
    return ['All', ...cats]
  }, [items, deals])

  const moodDeals = useMemo(() => {
    if (!mood) return deals
    const tagged = deals.filter(d =>
      String(d.mood_tags || '').toLowerCase().includes(mood)
    )
    // If mood has matching deals, show those first; still allow all via Deals tab
    return tagged.length > 0 ? tagged : deals
  }, [deals, mood])

  const showDeals = activeCategory === 'All' || activeCategory === 'Deals'
  const visibleItems = activeCategory === 'All' || activeCategory === 'Deals'
    ? (activeCategory === 'Deals' ? [] : items)
    : (items || []).filter(i => i.category === activeCategory)

  if ((!items || items.length === 0) && deals.length === 0) {
    return (
      <div style={{ padding: '40px 16px', textAlign: 'center', color: 'var(--text-muted)' }}>
        {t('cp_menu_prep')}
      </div>
    )
  }

  return (
    <div style={{ paddingBottom: 140 }}>
      {/* Category pills — the active highlight slides between them (shared layoutId) */}
      <div role="group" aria-label={t('menu_categories_aria')} style={{
        display: 'flex', gap: 8, overflowX: 'auto', padding: '4px 16px 14px',
        scrollbarWidth: 'none',
      }}>
        {categories.map(cat => {
          const active = activeCategory === cat
          return (
            <button
              key={cat}
              type="button"
              aria-pressed={active}
              onClick={() => setActiveCategory(cat)}
              style={{
                position: 'relative', flex: '0 0 auto', borderRadius: 999, minHeight: 36,
                padding: '8px 16px', fontSize: 13, fontWeight: 700, cursor: 'pointer',
                color: active ? 'var(--brand-primary-text)' : 'var(--ink)',
                background: active ? 'transparent' : 'var(--surface)',
                border: active ? 'none' : '1px solid var(--line)',
                boxShadow: active ? 'none' : '0 1px 3px rgba(0,0,0,0.08)',
              }}
            >
              {active && (
                <motion.span
                  layoutId="menu-category-pill"
                  aria-hidden="true"
                  transition={{ type: 'spring', stiffness: 520, damping: 40 }}
                  style={{
                    position: 'absolute', inset: 0, borderRadius: 999,
                    background: 'var(--brand-primary)',
                  }}
                />
              )}
              <span style={{ position: 'relative' }}>{cat === 'All' ? t('menu_all') : cat === 'Deals' ? t('menu_deals') : cat}</span>
            </button>
          )
        })}
      </div>

      {/* Deals section */}
      {showDeals && moodDeals.length > 0 && (
        <div style={{ padding: '0 16px 16px' }}>
          {activeCategory === 'All' && (
            <div style={{ fontWeight: 800, fontSize: 15, marginBottom: 10 }}>
              {mood ? t('menu_mood_deals') : t('menu_special_deals')}
            </div>
          )}
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            {moodDeals.map((deal, i) => {
              const cartKey = `deal:${deal.id}`
              const qty = cart[cartKey]?.qty || 0
              return (
                <motion.div
                  key={deal.id}
                  initial={{ opacity: 0, y: 12 }}
                  animate={{ opacity: 1, y: 0 }}
                  transition={{ delay: Math.min(i, 8) * 0.05, duration: 0.3, ease: EASE }}
                  style={{
                    display: 'flex', gap: 12, background: 'var(--surface)',
                    border: qty > 0 ? '2px solid var(--brand-primary)' : '1px solid var(--line)',
                    borderRadius: 14, padding: 12, alignItems: 'center',
                  }}
                >
                  <div style={{
                    width: 64, height: 64, borderRadius: 10, flexShrink: 0,
                    background: 'var(--paper-dim)', overflow: 'hidden',
                  }}>
                    {deal.photo_url
                      ? <img src={deal.photo_url} alt={deal.name || ''} loading="lazy" decoding="async" style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                      : <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 22 }}>🔥</div>}
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 800, fontSize: 14, color: 'var(--ink)' }}>{deal.name}</div>
                    <div style={{ fontSize: 12, color: 'var(--text-muted)', marginTop: 2, lineHeight: 1.35 }}>
                      {deal.description}
                    </div>
                    <div style={{ marginTop: 6, display: 'flex', alignItems: 'center', gap: 8 }}>
                      <span style={{ fontFamily: 'var(--mono)', fontWeight: 800, fontSize: 14 }}>
                        PKR {Number(deal.price).toFixed(0)}
                      </span>
                      {deal.original_price != null && Number(deal.original_price) > Number(deal.price) && (
                        <span style={{
                          fontFamily: 'var(--mono)', fontSize: 12, color: 'var(--text-muted)',
                          textDecoration: 'line-through',
                        }}>
                          {Number(deal.original_price).toFixed(0)}
                        </span>
                      )}
                    </div>
                  </div>
                  <Stepper
                    qty={qty}
                    label={deal.name}
                    onAdd={() => onAdd({
                      id: cartKey,
                      name: deal.name,
                      price: Number(deal.price),
                      isDeal: true,
                    })}
                    onRemove={() => onRemove({ id: cartKey })}
                  />
                </motion.div>
              )
            })}
          </div>
        </div>
      )}

      {/* Photo-forward 2-column grid for regular items */}
      {visibleItems.length > 0 && (
        <div className="menu-grid" style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12, padding: '0 16px' }}>
          {visibleItems.map((item, idx) => (
            <MenuCard
              key={item.id}
              item={item}
              index={idx}
              qty={item.variants?.length
                ? item.variants.reduce((sum, variant) => sum + (cart[item.id + ':' + variant.id]?.qty || 0), 0)
                : (cart[item.id]?.qty || 0)}
              onAdd={() => onAdd(item)}
              onRemove={() => onRemove(item)}
              onChoose={() => setSelectedItem(item)}
            />
          ))}
        </div>
      )}
      {selectedItem && (
        <VariantPicker item={selectedItem} onClose={() => setSelectedItem(null)}
          onSelect={variant => {
            onAdd({ ...selectedItem, cartKey: selectedItem.id + ':' + variant.id,
              variant_id: variant.id, variant_name: variant.name,
              variant_description: variant.description || '',
              cost_multiplier: Number(variant.recipe_multiplier) || 1, price: Number(variant.price) })
            setSelectedItem(null)
          }} />
      )}
    </div>
  )
}

function MenuCard({ item, qty, index, onAdd, onRemove, onChoose }) {
  const { lang } = useT()
  const name = itemName(item, lang)
  const soldOut = item.stock_quantity != null && Number(item.stock_quantity) <= 0
  const hasVariants = Array.isArray(item.variants) && item.variants.length > 0
  const availableVariants = hasVariants ? item.variants.filter(v => v.is_available !== false) : []
  const lowestVariantPrice = availableVariants.length ? Math.min(...availableVariants.map(v => Number(v.price) || 0)) : null
  const available = item.is_available !== false && !soldOut && (!hasVariants || availableVariants.length > 0)
  const ring = qty > 0

  return (
    <motion.div
      variants={cardVariants}
      custom={{ index, ring }}
      initial="hidden"
      animate="show"
      whileHover={available ? 'hover' : undefined}
      role="button"
      tabIndex={available ? 0 : -1}
      aria-label={available
        ? (hasVariants ? `${name}, from PKR ${Number(lowestVariantPrice).toFixed(0)}. Choose an option` : `${name}, PKR ${Number(item.price).toFixed(0)}. Add to cart`)
        : `${name}, unavailable`}
      aria-disabled={!available}
      onClick={(event) => {
        if (!available || event.target.closest('button')) return
        hasVariants ? onChoose() : onAdd()
      }}
      onKeyDown={(event) => {
        if (!available || event.target.closest('button')) return
        if (event.key === 'Enter' || event.key === ' ') {
          event.preventDefault()
          hasVariants ? onChoose() : onAdd()
        }
      }}
      style={{
        background: 'var(--surface)', borderRadius: 14, overflow: 'hidden',
        border: '1px solid var(--border, var(--line))',
        display: 'flex', flexDirection: 'column',
        cursor: available ? 'pointer' : 'default',
        outlineOffset: 3,
      }}
    >
      <div style={{
        display: 'flex', flexDirection: 'column', flex: 1,
        opacity: available ? 1 : 0.55,
      }}>
        <div style={{ position: 'relative', aspectRatio: '1 / 1', background: 'var(--paper-dim)', overflow: 'hidden' }}>
          {item.photo_url ? (
            <motion.img
              variants={imageVariants}
              src={item.photo_url}
              alt={name}
              loading="lazy"
              decoding="async"
              style={{ width: '100%', height: '100%', objectFit: 'cover', display: 'block' }}
            />
          ) : (
            <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--text-muted)', fontSize: 28 }}>🍽</div>
          )}
          {item.badge && (
            <span style={{
              position: 'absolute', top: 8, left: 8, background: 'var(--brand-primary)',
              color: 'var(--brand-primary-text)', fontSize: 10, fontWeight: 700,
              padding: '3px 8px', borderRadius: 999,
            }}>{item.badge}</span>
          )}
        </div>
        <div style={{ padding: '10px 10px 12px', display: 'flex', flexDirection: 'column', gap: 6, flex: 1 }}>
          <div style={{ fontWeight: 750, fontSize: 14, lineHeight: 1.3, color: 'var(--ink)', display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{name}</div>
          {item.description && (
            <div style={{ fontSize: 12, lineHeight: 1.35, color: 'var(--text-muted)', display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
              {item.description}
            </div>
          )}
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', flexWrap: 'wrap', gap: 6, marginTop: 'auto', paddingTop: 4 }}>
            <span style={{ fontFamily: 'var(--mono)', fontWeight: 800, fontSize: 13, whiteSpace: 'nowrap' }}>
              {hasVariants
                ? (lowestVariantPrice == null ? 'Sold out' : 'From PKR ' + Number(lowestVariantPrice).toFixed(0))
                : 'PKR ' + Number(item.price).toFixed(0)}
            </span>
            {available && (
              hasVariants
                ? <button type="button" onClick={event => { event.stopPropagation(); onChoose() }} style={{ minHeight: 34, border: '1px solid var(--brand-primary)', borderRadius: 9, padding: '0 10px', background: 'var(--surface)', color: 'var(--brand-primary)', fontWeight: 800, fontSize: 11 }}>Choose size</button>
                : <Stepper qty={qty} label={name} onAdd={onAdd} onRemove={onRemove} />
            )}
          </div>
        </div>
      </div>
    </motion.div>
  )
}

/**
 * Stepper — − qty + control. The + button flashes a checkmark on add,
 * and the quantity pops with a spring each time it changes.
 */
function Stepper({ qty, label, onAdd, onRemove }) {
  const { t } = useT()
  const [justAdded, setJustAdded] = useState(false)
  const timer = useRef(null)
  useEffect(() => () => clearTimeout(timer.current), [])

  const handleAdd = () => {
    onAdd()
    setJustAdded(true)
    clearTimeout(timer.current)
    timer.current = setTimeout(() => setJustAdded(false), 650)
  }

  // Keep the first add action compact and consistent with the quantity stepper.
  if (qty === 0) {
    return (
      <motion.button
        type="button"
        aria-label={t('menu_add_one', { name: label || t('menu_item') })}
        whileTap={{ scale: 0.96 }}
        onClick={handleAdd}
        style={{
          minWidth: 68,
          height: 34,
          padding: '0 11px',
          borderRadius: 9,
          border: '1px solid var(--brand-primary)',
          background: 'var(--surface)',
          color: 'var(--brand-primary-dark, var(--brand-primary))',
          fontWeight: 700,
          fontSize: 12,
          letterSpacing: '0.01em',
          cursor: 'pointer',
          display: 'inline-flex',
          alignItems: 'center',
          justifyContent: 'center',
          gap: 5,
          whiteSpace: 'nowrap',
        }}
      >
        <span aria-hidden="true" style={{ fontSize: 16, lineHeight: 1 }}>+</span>
        <span>{justAdded ? 'Added' : (t('menu_add') || 'Add')}</span>
      </motion.button>
    )
  }

  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 6, flex: '0 0 auto', justifyContent: 'flex-end' }}>
      <motion.button
        type="button"
        aria-label={t('menu_remove_one', { name: label || t('menu_item') })}
        whileTap={{ scale: 0.85 }}
        transition={SPRING_PRESS}
        onClick={onRemove}
        style={qtyBtn}
      >−</motion.button>
      <motion.span
        key={qty}
        initial={{ scale: 0.6, opacity: 0.4 }}
        animate={{ scale: 1, opacity: 1 }}
        transition={{ type: 'spring', stiffness: 500, damping: 22 }}
        aria-live="polite"
        style={{ fontWeight: 800, fontSize: 15, minWidth: 22, textAlign: 'center' }}
      >{qty}</motion.span>
      <motion.button
        type="button"
        aria-label={t('menu_add_one', { name: label || t('menu_item') })}
        whileTap={{ scale: 0.85 }}
        transition={SPRING_PRESS}
        onClick={handleAdd}
        style={{ ...qtyBtn, background: 'var(--brand-primary)', color: 'var(--brand-primary-text)', border: 'none' }}
      >
        <AnimatePresence mode="wait" initial={false}>
          {justAdded ? (
            <motion.svg
              key="check"
              width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor"
              strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"
              initial={{ scale: 0, rotate: -40 }}
              animate={{ scale: 1, rotate: 0 }}
              exit={{ scale: 0, opacity: 0 }}
              transition={{ type: 'spring', stiffness: 520, damping: 18 }}
            >
              <path d="M5 13l4 4L19 7" />
            </motion.svg>
          ) : (
            <motion.span key="plus" initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} aria-hidden="true">+</motion.span>
          )}
        </AnimatePresence>
      </motion.button>
    </div>
  )
}

function VariantPicker({ item, onClose, onSelect }) {
  const { lang } = useT()
  const name = itemName(item, lang)
  const variants = (item.variants || []).filter(v => v.is_available !== false)
  return (
    <div role="dialog" aria-modal="true" aria-label="Choose size" onMouseDown={e => { if (e.target === e.currentTarget) onClose() }} style={{ position: 'fixed', inset: 0, zIndex: 45, background: 'rgba(0,0,0,.55)', display: 'grid', placeItems: 'center', padding: 18 }}>
      <motion.div initial={{ opacity: 0, y: 12, scale: .98 }} animate={{ opacity: 1, y: 0, scale: 1 }} style={{ width: 'min(100%, 430px)', maxHeight: '80vh', overflowY: 'auto', background: 'var(--surface)', color: 'var(--ink)', border: '1px solid var(--line)', borderRadius: 16, padding: 16, boxShadow: '0 18px 50px rgba(0,0,0,.25)' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
          <div><div style={{ fontSize: 11, color: 'var(--text-muted)' }}>SELECT OPTION</div><h3 style={{ margin: '3px 0 0', fontSize: 18 }}>{name}</h3></div>
          <button type="button" onClick={onClose} aria-label="Close" style={{ border: 0, background: 'var(--paper-dim)', color: 'var(--ink)', borderRadius: 999, width: 34, height: 34 }}>✕</button>
        </div>
        <div style={{ display: 'grid', gap: 8, marginTop: 14 }}>
          {variants.map(variant => (
            <button key={variant.id} type="button" onClick={() => onSelect(variant)} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, textAlign: 'start', border: '1px solid var(--line)', borderRadius: 11, padding: 12, background: 'var(--paper)', color: 'var(--ink)', cursor: 'pointer' }}>
              <span><strong style={{ display: 'block', fontSize: 14 }}>{variant.name}</strong>{variant.description && <small style={{ display: 'block', color: 'var(--text-muted)', marginTop: 3 }}>{variant.description}</small>}</span>
              <strong style={{ fontFamily: 'var(--mono)', whiteSpace: 'nowrap' }}>PKR {Number(variant.price).toFixed(0)}</strong>
            </button>
          ))}
          {!variants.length && <div style={{ padding: 12, color: 'var(--text-muted)', fontSize: 13 }}>Abhi koi size available nahi hai.</div>}
        </div>
      </motion.div>
    </div>
  )
}

const qtyBtn = {
  width: 40, height: 40, borderRadius: 12, border: '1px solid var(--border, var(--line))',
  background: 'var(--surface)', fontWeight: 900, fontSize: 20, cursor: 'pointer',
  display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--ink)', whiteSpace: 'nowrap',
  flex: '0 0 auto',
}
