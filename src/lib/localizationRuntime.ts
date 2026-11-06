let activeLocale = 'en-NG'
let activeCurrency = 'NGN'
let activeTimeZone = (() => {
  try { return Intl.DateTimeFormat().resolvedOptions().timeZone || 'Africa/Lagos' }
  catch { return 'Africa/Lagos' }
})()

export function setActiveLocale(locale: string) {
  activeLocale = locale || 'en-NG'
}

export function getActiveLocale() {
  return activeLocale
}

export function toIntlLocale(language: string, countryCode = 'NG') {
  if (!language) return 'en-NG'
  if (language.includes('-')) return language
  return `${language}-${countryCode}`
}

export function setActiveCurrency(currency: string) {
  activeCurrency = currency || 'NGN'
}

export function getActiveCurrency() {
  return activeCurrency
}

export function setActiveTimeZone(timeZone: string) {
  try {
    activeTimeZone = new Intl.DateTimeFormat('en', { timeZone }).resolvedOptions().timeZone
  } catch {
    // Keep the last valid workspace time zone.
  }
}

export function getActiveTimeZone() {
  return activeTimeZone
}
