import { beforeEach, describe, expect, it } from 'vitest'
import { formatCurrency, formatNumber, formatDate, formatDateTime, formatRelativeTime } from '../../../src/lib/format'
import { setActiveLocale } from '../../../src/lib/localizationRuntime'

beforeEach(() => setActiveLocale('en-NG'))

describe('centralized locale formatting', () => {
  it('uses the active locale for currency and numbers', () => {
    setActiveLocale('en-NG')
    expect(formatCurrency(125000, 'NGN')).toContain('₦')
    expect(formatNumber(125000)).toContain('125')
    setActiveLocale('fr-FR')
    expect(formatCurrency(125000, 'EUR')).toMatch(/125/)
  })

  it('formats dates through the active locale', () => {
    setActiveLocale('en-NG')
    expect(formatDate('2026-01-15T12:00:00Z')).toMatch(/Jan/)
    expect(formatDateTime('2026-01-15T12:00:00Z')).toMatch(/Jan/)
  })

  it('localizes relative time instead of hard-coded English strings', () => {
    setActiveLocale('fr-FR')
    expect(formatRelativeTime(new Date(Date.now() - 60_000).toISOString())).toMatch(/minute/)
  })
})
