import { motion } from 'framer-motion'
import { FEATURE_LABELS, FEATURE_REQUIREMENTS, PLAN_TIERS } from '../utils/plans.js'

const EASE = [0.16, 1, 0.3, 1]

/**
 * Luxury upgrade prompt shown inside the Counter Dashboard when a restaurant
 * opens a feature that belongs to a higher SaaS tier (Growth or Pro).
 */
export default function UpgradeGate({ featureKey, onUpgrade, compact = false }) {
  const requiredTierId = FEATURE_REQUIREMENTS[featureKey] || 'growth'
  const tier = PLAN_TIERS[requiredTierId] || PLAN_TIERS.growth
  const meta = FEATURE_LABELS[featureKey] || {
    title: 'Premium Feature',
    description: `Upgrade to ${tier.name} to unlock this capability.`,
  }

  return (
    <motion.div
      initial={{ opacity: 0, y: 10 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.3, ease: EASE }}
      className="lux-upgrade-gate"
      style={{
        padding: compact ? 18 : 28,
        margin: compact ? '8px 0' : '20px auto',
        maxWidth: 640,
        borderRadius: 20,
        background: 'linear-gradient(145deg, rgba(18, 16, 13, 0.96), rgba(32, 26, 18, 0.95))',
        color: '#faf7f0',
        border: '1px solid rgba(226, 161, 58, 0.35)',
        boxShadow: '0 24px 48px -20px rgba(0,0,0,0.45)',
      }}
    >
      <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap', marginBottom: 10 }}>
        <span style={{
          display: 'inline-flex', alignItems: 'center', gap: 6,
          padding: '4px 12px', borderRadius: 999,
          fontSize: 11, fontWeight: 800, letterSpacing: '0.06em', textTransform: 'uppercase',
          background: 'rgba(226, 161, 58, 0.16)', color: '#f3c677',
          border: '1px solid rgba(226, 161, 58, 0.4)',
        }}>
          ★ {tier.name} Plan Feature
        </span>
        <span style={{ fontSize: 12, color: '#b8ad9f' }}>
          From PKR {tier.defaults.monthly.toLocaleString()}/month
        </span>
      </div>

      <h3 style={{ margin: '0 0 8px', fontFamily: 'var(--display)', fontSize: compact ? 18 : 22, color: '#fff' }}>
        {meta.title}
      </h3>
      <p style={{ margin: '0 0 16px', fontSize: 14, lineHeight: 1.6, color: '#d6cdc0' }}>
        {meta.description}
      </p>

      <div style={{ display: 'grid', gap: 6, marginBottom: 18 }}>
        {tier.features.slice(0, 4).map(f => (
          <div key={f} style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 13, color: '#e9e2d6' }}>
            <span style={{ color: '#e2a13a', fontWeight: 900 }}>✓</span>
            <span>{f}</span>
          </div>
        ))}
      </div>

      {onUpgrade && (
        <button
          type="button"
          onClick={onUpgrade}
          style={{
            border: 'none', borderRadius: 12, padding: '12px 20px',
            background: 'linear-gradient(135deg, #e2a13a, #b87d1f)',
            color: '#110d07', fontWeight: 800, fontSize: 14, cursor: 'pointer',
            boxShadow: '0 10px 24px -10px rgba(226, 161, 58, 0.6)',
          }}
        >
          Upgrade to {tier.name} →
        </button>
      )}
    </motion.div>
  )
}
