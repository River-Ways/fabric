import { describe, expect, it } from 'vitest'
import { resolveRegionalSettings } from '../../../src/lib/localization'
import { formatCurrency } from '../../../src/lib/format'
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

  it('formats currency from the active regional locale without a hard-coded dollar fallback', () => {
    setActiveLocale('fr-FR')
    expect(formatCurrency(1234.5)).toContain('€')
    setActiveLocale('en-NG')
    expect(formatCurrency(1234.5)).toContain('₦')
  })
})
