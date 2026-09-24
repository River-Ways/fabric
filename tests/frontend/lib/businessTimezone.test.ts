import { describe, it, expect } from 'vitest'
import {
  DEFAULT_BUSINESS_TIMEZONE,
  businessDateKey,
  resolveBusinessTimezone,
} from '../../../src/lib/businessTimezone'

describe('businessTimezone — attendance day key must match the server', () => {
  it('defaults to the same zone the SQL coalesce falls back to', () => {
    expect(DEFAULT_BUSINESS_TIMEZONE).toBe('Africa/Lagos')
    expect(resolveBusinessTimezone(undefined)).toBe('Africa/Lagos')
    expect(resolveBusinessTimezone(null)).toBe('Africa/Lagos')
    expect(resolveBusinessTimezone('')).toBe('Africa/Lagos')
    expect(resolveBusinessTimezone('   ')).toBe('Africa/Lagos')
  })

  it('accepts a valid IANA zone unchanged', () => {
    expect(resolveBusinessTimezone('Europe/London')).toBe('Europe/London')
    expect(resolveBusinessTimezone('America/New_York')).toBe('America/New_York')
    expect(resolveBusinessTimezone('Africa/Accra')).toBe('Africa/Accra')
  })

  it('falls back instead of throwing on a malformed zone', () => {
    expect(resolveBusinessTimezone('Not/AZone')).toBe('Africa/Lagos')
    expect(resolveBusinessTimezone('GMT+1')).toBe('Africa/Lagos')
  })

  it('uses Lagos for a Lagos business (no behaviour change from the old code)', () => {
    // 2026-09-23T12:00Z is 13:00 on the 23rd in Lagos (UTC+1).
    expect(businessDateKey(new Date('2026-09-23T12:00:00Z'), 'Africa/Lagos')).toBe('2026-09-23')
  })

  it('rolls to the next local day once Lagos passes midnight (23:00Z)', () => {
    expect(businessDateKey(new Date('2026-09-23T23:30:00Z'), 'Africa/Lagos')).toBe('2026-09-24')
  })

  it('produces a DIFFERENT day than Lagos for a zone past the date line', () => {
    const instant = new Date('2026-09-23T23:30:00Z')
    // Auckland is UTC+13 — the same instant is already the 24th there. The old
    // hardcoded Lagos key would have looked for a row the server did not write.
    expect(businessDateKey(instant, 'Pacific/Auckland')).toBe('2026-09-24')
  })

  it('produces a different day for a zone behind UTC', () => {
    const instant = new Date('2026-09-23T02:00:00Z')
    // Los Angeles is UTC-7 — still the 22nd locally.
    expect(businessDateKey(instant, 'America/Los_Angeles')).toBe('2026-09-22')
    expect(businessDateKey(instant, 'Africa/Lagos')).toBe('2026-09-23')
  })

  it('is stable across the Lagos midnight boundary', () => {
    expect(businessDateKey(new Date('2026-09-23T22:59:59Z'), 'Africa/Lagos')).toBe('2026-09-23')
    expect(businessDateKey(new Date('2026-09-23T23:00:00Z'), 'Africa/Lagos')).toBe('2026-09-24')
  })

  it('returns an ISO YYYY-MM-DD key, matching the date column format', () => {
    expect(businessDateKey(new Date('2026-01-05T12:00:00Z'), 'UTC')).toMatch(/^\d{4}-\d{2}-\d{2}$/)
    expect(businessDateKey(new Date('2026-01-05T12:00:00Z'), 'UTC')).toBe('2026-01-05')
  })

  it('falls back to Lagos for an unknown zone rather than blanking the page', () => {
    const instant = new Date('2026-09-23T23:30:00Z')
    expect(businessDateKey(instant, 'Bogus/Zone')).toBe(businessDateKey(instant, 'Africa/Lagos'))
  })
})
