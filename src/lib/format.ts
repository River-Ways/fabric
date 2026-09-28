/**
 * Centralized formatting utilities.
 * Uses native Intl APIs — zero dependencies.
 * All date/currency formatting in the app should funnel through these
 * to prevent the 20+ duplicate implementations that existed before.
 */

import { getActiveLocale, toIntlLocale } from './localizationRuntime'


function currentIntlLocale(countryCode?: string) {
  return toIntlLocale(getActiveLocale(), countryCode)
}

function defaultCurrencyForLocale(): string {
  const locale = getActiveLocale()
  const region = locale.includes('-') ? locale.split('-')[1].toUpperCase() : ''
  const currencies: Record<string, string> = {
    NG: 'NGN', US: 'USD', GB: 'GBP', FR: 'EUR', DE: 'EUR', ES: 'EUR', PT: 'EUR',
    IT: 'EUR', NL: 'EUR', BE: 'EUR', AT: 'EUR', IE: 'EUR', FI: 'EUR', GR: 'EUR',
    CA: 'CAD', AU: 'AUD', NZ: 'NZD', IN: 'INR', CN: 'CNY', JP: 'JPY', KR: 'KRW',
    BR: 'BRL', MX: 'MXN', ZA: 'ZAR', GH: 'GHS', KE: 'KES', TZ: 'TZS', EG: 'EGP',
    AE: 'AED', SA: 'SAR', QA: 'QAR', CH: 'CHF', SG: 'SGD', HK: 'HKD', TR: 'TRY',
  }
  return currencies[region] || 'USD'
}

export function formatDate(
  dateStr: string | Date,
  opts: Intl.DateTimeFormatOptions = {},
): string {
  const d = typeof dateStr === 'string' ? new Date(dateStr) : dateStr
  if (isNaN(d.getTime())) return '—'
  return new Intl.DateTimeFormat(currentIntlLocale(), {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    ...opts,
  }).format(d)
}

export function formatDateTime(dateStr: string | Date): string {
  return formatDate(dateStr, {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  })
}

export function formatNumber(value: number, opts: Intl.NumberFormatOptions = {}): string {
  return new Intl.NumberFormat(currentIntlLocale(), opts).format(value)
}

export function formatCurrency(
  amount: number,
  currency?: string,
  opts: Intl.NumberFormatOptions = {},
): string {
  return new Intl.NumberFormat(currentIntlLocale(), {
    style: 'currency',
    currency: currency || defaultCurrencyForLocale(),
    minimumFractionDigits: 0,
    maximumFractionDigits: 0,
    ...opts,
  }).format(amount || 0)
}

/** Compact currency for dashboards: ₦1.2K, ₦3.4M */
export function formatCompactCurrency(amount: number, currency?: string): string {
  const abs = Math.abs(amount || 0)
  const resolvedCurrency = currency || defaultCurrencyForLocale()
  const locale = currentIntlLocale()
  const parts = new Intl.NumberFormat(locale, { style: 'currency', currency: resolvedCurrency, notation: 'compact', maximumFractionDigits: 1 }).formatToParts(amount || 0)
  return parts.map((part) => part.value).join('')
}

export function formatRelativeTime(iso: string): string {
  const date = new Date(iso)
  if (Number.isNaN(date.getTime())) return '—'
  const seconds = Math.round((date.getTime() - Date.now()) / 1000)
  const abs = Math.abs(seconds)
  const [value, unit] = abs < 60 ? [Math.round(seconds), 'second']
    : abs < 3600 ? [Math.round(seconds / 60), 'minute']
    : abs < 86400 ? [Math.round(seconds / 3600), 'hour']
    : abs < 604800 ? [Math.round(seconds / 86400), 'day']
    : abs < 2592000 ? [Math.round(seconds / 604800), 'week']
    : abs < 31536000 ? [Math.round(seconds / 2592000), 'month']
    : [Math.round(seconds / 31536000), 'year']
  if (value === 0) return 'just now'
  return new Intl.RelativeTimeFormat(currentIntlLocale(), { numeric: 'auto' }).format(value, unit as Intl.RelativeTimeFormatUnit)
}

export function timeAgo(iso: string): string {
  const date = new Date(iso)
  if (isNaN(date.getTime())) return '—'
  const seconds = Math.floor((Date.now() - date.getTime()) / 1000)
  if (seconds < 60) return 'just now'
  const minutes = Math.floor(seconds / 60)
  if (minutes < 60) return `${minutes}m ago`
  const hours = Math.floor(minutes / 60)
  if (hours < 24) return `${hours}h ago`
  const days = Math.floor(hours / 24)
  if (days < 7) return `${days}d ago`
  const weeks = Math.floor(days / 7)
  if (weeks < 4) return `${weeks}w ago`
  const months = Math.floor(days / 30)
  if (months < 12) return `${months}mo ago`
  return `${Math.floor(days / 365)}y ago`
}

export function formatTime(value: string | Date): string {
  const date = typeof value === 'string' ? new Date(value) : value
  if (Number.isNaN(date.getTime())) return '—'
  return new Intl.DateTimeFormat(currentIntlLocale(), { hour: '2-digit', minute: '2-digit' }).format(date)
}
