/**
 * SaaS plan tiers, pricing defaults, and feature entitlements for Table Order.
 *
 * Trial & Complimentary accounts unlock full `pro` features ("reverse trial")
 * so restaurants experience the entire luxury suite before choosing a tier.
 */

export const TIER_ORDER = ['starter', 'growth', 'pro']

export const PLAN_TIERS = {
  starter: {
    id: 'starter',
    name: 'Starter',
    tagline: 'Essential QR table ordering & counter POS',
    badge: 'Essential',
    accent: '#94a3b8',
    maxMenuItems: 15,
    defaults: { monthly: 3500, six_months: 19000, yearly: 35000 },
    features: [
      'QR Table & Takeaway Ordering',
      'Live Counter POS + Sound Alerts',
      'KOT & Thermal Bill Printing',
      'Up to 15 Menu Items + Branded QRs',
      'Logo Auto-Theme Branding',
    ],
  },
  growth: {
    id: 'growth',
    name: 'Growth',
    tagline: 'Commission-free delivery & online payment verification',
    badge: 'Most Popular',
    accent: '#e2a13a',
    maxMenuItems: Infinity,
    defaults: { monthly: 6500, six_months: 35000, yearly: 65000 },
    features: [
      'Everything in Starter + Unlimited Menu',
      'Deals & Mood-Based Combos',
      '26-Language Menu Translations',
      'Branded Home Delivery + Area Charges',
      'JazzCash / Easypaisa / Raast Verification + Delivery PIN',
      'Promo Popups & Loyalty Cards',
    ],
  },
  pro: {
    id: 'pro',
    name: 'Pro Luxury',
    tagline: 'Full multi-branch control, riders & kitchen profit engine',
    badge: 'Complete Suite',
    accent: '#c084fc',
    maxMenuItems: Infinity,
    defaults: { monthly: 12000, six_months: 65000, yearly: 120000 },
    features: [
      'Everything in Growth',
      'Live Rider App + GPS Tracking & PIN Handover',
      'Kitchen Costing, Recipes & Waste/Theft Alerts',
      'Multi-Branch Management & Area Routing',
      'Tax / NTN Bill Identity & EOD PDF Reports',
    ],
  },
}

export const FEATURE_REQUIREMENTS = {
  // Growth tier features
  unlimited_menu: 'growth',
  deals: 'growth',
  menu_translations: 'growth',
  delivery_areas: 'growth',
  online_payments: 'growth',
  promo_popups: 'growth',

  // Pro tier features
  costing_center: 'pro',
  rider_portal: 'pro',
  multi_branch: 'pro',
  tax_identity: 'pro',
}

export const FEATURE_LABELS = {
  unlimited_menu: {
    title: 'Unlimited Menu Items',
    description: 'Starter plan supports up to 15 menu items. Upgrade to Growth for unlimited menu items and combo deals.',
  },
  deals: {
    title: 'Deals & Mood Combos',
    description: 'Create time-limited combos, strikethrough pricing, and mood-based recommendations on Growth or Pro.',
  },
  menu_translations: {
    title: '26-Language Menu Translations',
    description: 'Serve tourists and multilingual guests with custom Urdu, Arabic, and international item names.',
  },
  delivery_areas: {
    title: 'Home Delivery & Area Pricing',
    description: 'Launch commission-free direct delivery with per-area delivery fees and branded delivery QRs.',
  },
  online_payments: {
    title: 'Online Payment Verification',
    description: 'Accept JazzCash, Easypaisa, Raast, and Bank Transfers with staff verification and tamper-proof Delivery PINs.',
  },
  promo_popups: {
    title: 'Customer Promo Popups',
    description: 'Promote high-margin specials and direct delivery discounts right when guests scan your QR.',
  },
  costing_center: {
    title: 'Kitchen Costing, Recipes & Waste Alerts',
    description: 'Track raw material costs, exact per-plate margins, overheads, and abnormal ingredient waste/theft.',
  },
  rider_portal: {
    title: 'Rider Live App & GPS Tracking',
    description: 'Give riders their own PIN-protected mobile portal with instant alarm alerts, live map tracking, and PIN delivery verification.',
  },
  multi_branch: {
    title: 'Multi-Branch Area Routing',
    description: 'Manage multiple restaurant branches and automatically route delivery QR orders to the nearest open branch.',
  },
  tax_identity: {
    title: 'Tax / NTN & STRN Compliance',
    description: 'Configure custom GST/tax rates and print NTN/STRN details on thermal customer receipts.',
  },
}

export function normalizeTier(raw) {
  const v = String(raw || '').toLowerCase().trim()
  return TIER_ORDER.includes(v) ? v : 'growth'
}

export function getEffectiveTier(planInfo) {
  if (!planInfo) return 'growth'
  const status = String(planInfo.status || planInfo.plan_status || '').toLowerCase()
  if (status === 'trial' || status === 'complimentary') return 'pro'
  return normalizeTier(planInfo.plan_tier || 'growth')
}

export function hasFeature(planInfo, featureKey) {
  const required = FEATURE_REQUIREMENTS[featureKey]
  if (!required) return true
  const current = getEffectiveTier(planInfo)
  return TIER_ORDER.indexOf(current) >= TIER_ORDER.indexOf(required)
}

export function getMenuItemLimit(planInfo) {
  const tier = getEffectiveTier(planInfo)
  return PLAN_TIERS[tier]?.maxMenuItems ?? Infinity
}
