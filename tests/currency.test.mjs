import test from 'node:test'
import assert from 'node:assert/strict'
import { DEFAULT_CURRENCY, formatCurrency, normalizeCurrencyCode } from '../src/utils/currency.js'

test('keeps PKR as the backward-compatible default', () => {
  assert.equal(DEFAULT_CURRENCY, 'PKR')
  assert.equal(normalizeCurrencyCode(), 'PKR')
  assert.match(formatCurrency(1250), /PKR|Rs/)
})

test('normalizes valid ISO currency codes', () => {
  assert.equal(normalizeCurrencyCode('usd'), 'USD')
  assert.equal(normalizeCurrencyCode('AED'), 'AED')
})

test('falls back safely for invalid currency codes', () => {
  assert.equal(normalizeCurrencyCode('NOT-A-CURRENCY'), 'PKR')
  assert.doesNotThrow(() => formatCurrency(100, '???'))
})

test('formats currencies with the requested locale', () => {
  assert.match(formatCurrency(1250, 'USD', 'en-US'), /\\$/)
  assert.match(formatCurrency(1250, 'GBP', 'en-GB'), /£/)
})

test('handles invalid amounts without emitting NaN', () => {
  assert.doesNotMatch(formatCurrency('not-a-number', 'USD', 'en-US'), /NaN/)
  assert.doesNotMatch(formatCurrency(Infinity, 'EUR', 'de-DE'), /Infinity/)
})

test('does not allow formatting options to override the tenant currency or style', () => {
  const result = formatCurrency(1250, 'USD', 'en-US', {
    currency: 'EUR',
    style: 'decimal',
  })
  assert.match(result, /\\$/)
  assert.doesNotMatch(result, /€/)
})

test('falls back to PKR for an invalid locale', () => {
  const result = formatCurrency(1250, 'USD', 'not_a_locale')
  assert.match(result, /PKR|Rs/)
})
