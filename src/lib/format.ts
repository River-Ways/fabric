/**
 * Centralized formatting utilities.
 * All customer-facing date, time, number and currency presentation should
 * funnel through these helpers so language and business currency remain
 * independent concerns.
 */
import { getActiveCurrency, getActiveLocale, toIntlLocale } from './localizationRuntime'

function currentIntlLocale(countryCode?: string) {
  return toIntlLocale(getActiveLocale(), countryCode)
}

export function formatDate(dateStr: string | Date, opts: Intl.DateTimeFormatOptions = {}): string {
  const d = typeof dateStr === 'string' ? new Date(dateStr) : dateStr
  if (Number.isNaN(d.getTime())) return '—'
  return new Intl.DateTimeFormat(currentIntlLocale(), {
    year: 'numeric', month: 'short', day: 'numeric', ...opts,
  }).format(d)
}

export function formatDateTime(dateStr: string | Date): string {
  return formatDate(dateStr, { year: 'numeric', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' })
}

export function formatMonth(date: string | Date): string {
  const d = typeof date === 'string' ? new Date(date) : date
  if (Number.isNaN(d.getTime())) return '—'
  return new Intl.DateTimeFormat(currentIntlLocale(), { month: 'long' }).format(d)
}

export function formatMonthYear(date: string | Date): string {
  const d = typeof date === 'string' ? new Date(date) : date
  if (Number.isNaN(d.getTime())) return '—'
  return new Intl.DateTimeFormat(currentIntlLocale(), { month: 'long', year: 'numeric' }).format(d)
}

export function formatNumber(value: number, opts: Intl.NumberFormatOptions = {}): string {
  return new Intl.NumberFormat(currentIntlLocale(), opts).format(value)
}

export function formatCurrency(amount: number, currency?: string, opts: Intl.NumberFormatOptions = {}): string {
  return new Intl.NumberFormat(currentIntlLocale(), {
    style: 'currency',
    currency: currency || getActiveCurrency(),
    minimumFractionDigits: 0,
    maximumFractionDigits: 0,
    ...opts,
  }).format(amount || 0)
}

export function formatCompactCurrency(amount: number, currency?: string): string {
  return new Intl.NumberFormat(currentIntlLocale(), {
    style: 'currency',
    currency: currency || getActiveCurrency(),
    notation: 'compact',
    maximumFractionDigits: 1,
  }).format(amount || 0)
}

export function formatRelativeTime(iso: string): string {
  const date = new Date(iso)
  if (Number.isNaN(date.getTime())) return '—'
  const seconds = Math.round((date.getTime() - Date.now()) / 1000)
  const abs = Math.abs(seconds)
  const [value, unit] = abs < 60 ? [seconds, 'second']
    : abs < 3600 ? [Math.round(seconds / 60), 'minute']
    : abs < 86400 ? [Math.round(seconds / 3600), 'hour']
    : abs < 604800 ? [Math.round(seconds / 86400), 'day']
    : abs < 2592000 ? [Math.round(seconds / 604800), 'week']
    : abs < 31536000 ? [Math.round(seconds / 2592000), 'month']
    : [Math.round(seconds / 31536000), 'year']
  return new Intl.RelativeTimeFormat(currentIntlLocale(), { numeric: 'auto' })
    .format(value, unit as Intl.RelativeTimeFormatUnit)
}

export function timeAgo(iso: string): string {
  return formatRelativeTime(iso)
}

export function formatTime(value: string | Date, opts: Intl.DateTimeFormatOptions = {}): string {
  const date = typeof value === 'string' ? new Date(value) : value
  if (Number.isNaN(date.getTime())) return '—'
  return new Intl.DateTimeFormat(currentIntlLocale(), { hour: '2-digit', minute: '2-digit', ...opts }).format(date)
}
