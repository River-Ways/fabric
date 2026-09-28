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
  return 'NGN'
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

export function timeAgo(iso: string): string {
  const locale = currentIntlLocale()
  const date = new Date(iso)
  if (isNaN(date.getTime())) return '—'
  const seconds = Math.floor((Date.now() - date.getTime()) / 1000)
  if (seconds < 60) return new Intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(0, 'second')
  const minutes = Math.floor(seconds / 60)
  if (minutes < 60) return new Intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(-minutes, 'minute')
  const hours = Math.floor(minutes / 60)
  if (hours < 24) return new Intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(-hours, 'hour')
  const days = Math.floor(hours / 24)
  if (days < 7) return new Intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(-days, 'day')
  const weeks = Math.floor(days / 7)
  if (weeks < 4) return new Intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(-weeks, 'week')
  const months = Math.floor(days / 30)
  if (months < 12) return new Intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(-months, 'month')
  return new Intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(-Math.floor(days / 365), 'year')
}

export function formatTime(value: string | Date): string {
  const date = typeof value === 'string' ? new Date(value) : value
  if (Number.isNaN(date.getTime())) return '—'
  return new Intl.DateTimeFormat(currentIntlLocale(), { hour: '2-digit', minute: '2-digit' }).format(date)
}
