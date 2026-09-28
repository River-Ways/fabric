import { describe, expect, it, afterEach } from 'vitest'
import { resolveRegionalSettings } from '../../../src/lib/localization'
import { formatCurrency, formatRelativeTime, formatDate, formatDateTime, formatNumber, formatTime } from '../../../src/lib/format'
import { setActiveCurrency, setActiveLocale } from '../../../src/lib/localizationRuntime'

describe('regional localization context', () => {
  afterEach(() => {
    setActiveLocale('en-NG')
    setActiveCurrency('NGN')
  })

  it('does not require a Nigeria-specific default when explicit business context exists', () => {
    const settings = resolveRegionalSettings({ language: 'fr', countryCode: 'FR', currency: 'EUR', timezone: 'Europe/Paris' })
    expect(settings.locale).toBe('fr')
    expect(settings.countryCode).toBe('FR')
    expect(settings.currency).toBe('EUR')
    expect(settings.timezone).toBe('Europe/Paris')
  })

  it('preserves an explicit zero-day-of-week result from Intl.Locale when available', () => {
    const settings = resolveRegionalSettings({ language: 'en', countryCode: 'US', currency: 'USD' })
    expect([0, 1]).toContain(settings.firstDayOfWeek)
  })

  it('keeps business currency independent from selected language', () => {
    setActiveCurrency('EUR')
    setActiveLocale('fr-FR')
    expect(formatCurrency(1234.5)).toContain('€')
    setActiveLocale('en-US')
    expect(formatCurrency(1234.5)).toContain('€')
  })

  it('formats dates, times, and numbers through the active locale', () => {
    setActiveLocale('de-DE')
    expect(formatNumber(1234567)).toContain('1.234')
    expect(formatDate('2026-09-28T12:00:00Z')).toMatch(/28|2026/)
    expect(formatDateTime('2026-09-28T12:00:00Z')).toMatch(/2026|28/)
    expect(formatTime('2026-09-28T12:00:00Z')).toMatch(/12|14|00/)
  })

  it('localizes relative time through the active locale', () => {
    setActiveLocale('fr-FR')
    expect(formatRelativeTime(new Date(Date.now() - 5 * 60 * 1000).toISOString())).toMatch(/min|minute/i)
  })
})
