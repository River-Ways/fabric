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


export type RegionalContextInput = {
  language?: string | null
  countryCode?: string | null
  currency?: string | null
  currencyDisplay?: 'symbol' | 'code' | null
  timezone?: string | null
}

export function resolveRegionalSettings(input: RegionalContextInput = {}): RegionalSettings {
  const language = (input.language || DEFAULT_REGIONAL_SETTINGS.locale).toLowerCase()
  const countryCode = (input.countryCode || DEFAULT_REGIONAL_SETTINGS.countryCode).toUpperCase()
  const localeTag = countryCode ? `${language}-${countryCode}` : language

  let firstDayOfWeek: 0 | 1 = DEFAULT_REGIONAL_SETTINGS.firstDayOfWeek
  try {
    const locale = new Intl.Locale(localeTag)
    const getWeekInfo = (locale as Intl.Locale & { getWeekInfo?: () => { firstDay?: number } }).getWeekInfo
    const weekInfo = typeof getWeekInfo === 'function' ? getWeekInfo.call(locale) : undefined
    if (weekInfo?.firstDay === 7) firstDayOfWeek = 0
    else if (weekInfo?.firstDay === 1) firstDayOfWeek = 1
  } catch {
    // Keep the safe product default when an environment lacks Locale.weekInfo.
  }

  let numberSystem = DEFAULT_REGIONAL_SETTINGS.numberSystem
  try {
    const locale = new Intl.Locale(localeTag)
    numberSystem = locale.numberingSystem || numberSystem
  } catch {
    // Keep the safe default.
  }

  return {
    locale: language,
    countryCode,
    currency: (input.currency || DEFAULT_REGIONAL_SETTINGS.currency).toUpperCase(),
    currencyDisplay: input.currencyDisplay || DEFAULT_REGIONAL_SETTINGS.currencyDisplay,
    timezone: input.timezone || DEFAULT_REGIONAL_SETTINGS.timezone,
    dateFormat: DEFAULT_REGIONAL_SETTINGS.dateFormat,
    firstDayOfWeek,
    numberSystem,
  }
}
