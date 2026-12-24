/**
 * Shared, tenant-safe money formatting foundation.
 *
 * This helper deliberately does not read global app settings or infer a
 * restaurant's currency. Callers must pass the currency code saved for that
 * restaurant/order. The default remains PKR for backward compatibility.
 */
export const DEFAULT_CURRENCY = 'PKR'
export const DEFAULT_CURRENCY_LOCALE = 'en-PK'

const ISO_CURRENCY_CODE = /^[A-Z]{3}$/

export function normalizeCurrencyCode(value, fallback = DEFAULT_CURRENCY) {
  const candidate = String(value || '').trim().toUpperCase()
  if (!ISO_CURRENCY_CODE.test(candidate)) return fallback
  try {
    // Intl validates whether the code is supported as an ISO 4217 currency.
    new Intl.NumberFormat('en', { style: 'currency', currency: candidate })
    return candidate
  } catch {
    return fallback
  }
}

export function formatCurrency(
  amount,
  currencyCode = DEFAULT_CURRENCY,
  locale = DEFAULT_CURRENCY_LOCALE,
  options = {},
) {
  const numericAmount = Number(amount)
  const safeAmount = Number.isFinite(numericAmount) ? numericAmount : 0
  const currency = normalizeCurrencyCode(currencyCode)
  const safeLocale = typeof locale === 'string' && locale.trim() ? locale : DEFAULT_CURRENCY_LOCALE

  try {
    return new Intl.NumberFormat(safeLocale, {
      style: 'currency',
      currency,
      ...options,
    }).format(safeAmount)
  } catch {
    return new Intl.NumberFormat(DEFAULT_CURRENCY_LOCALE, {
      style: 'currency',
      currency: DEFAULT_CURRENCY,
      ...options,
    }).format(safeAmount)
  }
}
