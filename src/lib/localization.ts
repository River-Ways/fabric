import type { GlobalLanguage } from './languageRegistry'

export type SupportedLocale = GlobalLanguage['code']

export type RegionalSettings = {
  locale: SupportedLocale
  countryCode: string
  currency: string
  currencyDisplay: 'symbol' | 'code'
  timezone: string
  dateFormat: string
  firstDayOfWeek: 0 | 1
  numberSystem: string
}

export const DEFAULT_REGIONAL_SETTINGS: RegionalSettings = {
  locale: 'en',
  countryCode: 'NG',
  currency: 'NGN',
  currencyDisplay: 'symbol',
  timezone: 'Africa/Lagos',
  dateFormat: 'dd/MM/yyyy',
  firstDayOfWeek: 1,
  numberSystem: 'latn',
}

export function formatLocalizedCurrency(amount: number, settings: RegionalSettings) {
  const locale = `${settings.locale}-${settings.countryCode}`
  return new Intl.NumberFormat(locale, {
    style: 'currency',
    currency: settings.currency,
    currencyDisplay: settings.currencyDisplay,
    maximumFractionDigits: 2,
  }).format(amount)
}

export function formatLocalizedNumber(amount: number, settings: RegionalSettings) {
  return new Intl.NumberFormat(`${settings.locale}-${settings.countryCode}`, {
    maximumFractionDigits: 2,
  }).format(amount)
}


export function formatLocalizedDate(value: string | Date, settings: RegionalSettings, options: Intl.DateTimeFormatOptions = {}) {
  const date = typeof value === 'string' ? new Date(value) : value
  if (Number.isNaN(date.getTime())) return '—'
  return new Intl.DateTimeFormat(`${settings.locale}-${settings.countryCode}`, {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    ...options,
  }).format(date)
}

export function formatLocalizedDateTime(value: string | Date, settings: RegionalSettings) {
  return formatLocalizedDate(value, settings, {
    year: 'numeric', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit',
  })
}
