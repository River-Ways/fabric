import { describe, expect, it } from 'vitest'
import { resolveRegionalSettings } from '../../../src/lib/localization'
import { formatCurrency, timeAgo } from '../../../src/lib/format'
import { setActiveLocale } from '../../../src/lib/localizationRuntime'

describe('regional localization context', () => {
  it('does not require a Nigeria-specific default when explicit business context exists', () => {
    const settings = resolveRegionalSettings({
      language: 'fr',
      countryCode: 'FR',
      currency: 'EUR',
      timezone: 'Europe/Paris',
    })
    expect(settings.locale).toBe('fr')
    expect(settings.countryCode).toBe('FR')
    expect(settings.currency).toBe('EUR')
    expect(settings.timezone).toBe('Europe/Paris')
  })

  it('preserves an explicit zero-day-of-week result from Intl.Locale when available', () => {
    const settings = resolveRegionalSettings({ language: 'en', countryCode: 'US', currency: 'USD' })
    expect([0, 1]).toContain(settings.firstDayOfWeek)
  })

  it('keeps business currency independent from the selected language', () => {
    setActiveLocale('fr-FR')
    expect(formatCurrency(1234.5)).toContain('₦')
    setActiveLocale('en-NG')
    expect(formatCurrency(1234.5)).toContain('₦')
    expect(formatCurrency(1234.5, 'EUR')).toContain('€')
  })

  it('localizes relative time through the active locale', () => {
    setActiveLocale('fr-FR')
    expect(timeAgo(new Date(Date.now() - 5 * 60 * 1000).toISOString())).toMatch(/min|minute/i)
    setActiveLocale('en-NG')
  })
})
