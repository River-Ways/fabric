let activeLocale = 'en-NG'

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
