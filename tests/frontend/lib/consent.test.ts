/**
 * Consent contract tests.
 *
 * The defects these lock down, all present in the previous banner:
 *   - `ad_user_data` / `ad_personalization` were never updated, so the four
 *     Consent Mode signals could disagree with the visitor's actual choice.
 *   - The stored record had no version, so changing the category set would
 *     silently inherit stale permission instead of re-asking.
 *   - Consent could not be withdrawn: the banner only rendered when no record
 *     existed, making the first decision permanent.
 */
import { beforeEach, describe, expect, it, vi } from 'vitest'
import {
  ACCEPT_ALL,
  CONSENT_VERSION,
  DENY_ALL,
  hasOptionalConsent,
  readConsent,
  revokeAllConsent,
  toConsentMode,
  writeConsent,
} from '../../../src/lib/consent'

const gtag = vi.fn()

beforeEach(() => {
  localStorage.clear()
  gtag.mockClear()
  ;(window as unknown as { gtag?: unknown }).gtag = gtag
})

describe('toConsentMode', () => {
  it('denies every optional signal by default', () => {
    expect(toConsentMode(DENY_ALL)).toEqual({
      analytics_storage: 'denied',
      ad_storage: 'denied',
      ad_user_data: 'denied',
      ad_personalization: 'denied',
      functionality_storage: 'denied',
      personalization_storage: 'denied',
    })
  })

  it('grants every signal only on full consent', () => {
    expect(toConsentMode(ACCEPT_ALL)).toEqual({
      analytics_storage: 'granted',
      ad_storage: 'granted',
      ad_user_data: 'granted',
      ad_personalization: 'granted',
      functionality_storage: 'granted',
      personalization_storage: 'granted',
    })
  })

  it('maps every category the panel offers onto at least one signal', () => {
    // A category the visitor can toggle but which maps to no signal is a
    // choice that does nothing. Grant each optional category in isolation and
    // assert something actually changed.
    const optional: Array<keyof typeof DENY_ALL> = ['functional', 'analytics', 'marketing', 'personalizedAdvertising']
    const baseline = JSON.stringify(toConsentMode(DENY_ALL))
    for (const category of optional) {
      const mode = toConsentMode({ ...DENY_ALL, [category]: true })
      expect(JSON.stringify(mode), `category ${category} must affect a signal`).not.toBe(baseline)
    }
  })

  it('does not infer ad personalisation from marketing consent', () => {
    // The regression: a broad marketing opt-in used to imply permission to
    // personalise ads. Sending user data for ad personalisation is the more
    // invasive purpose and needs its own consent.
    const mode = toConsentMode({ ...DENY_ALL, marketing: true })
    expect(mode.ad_storage).toBe('granted')
    expect(mode.ad_user_data).toBe('denied')
    expect(mode.ad_personalization).toBe('denied')
  })

  it('keeps analytics independent of advertising', () => {
    const mode = toConsentMode({ ...DENY_ALL, analytics: true })
    expect(mode.analytics_storage).toBe('granted')
    expect(mode.ad_storage).toBe('denied')
  })

  it('grants ad signals only from the personalised-advertising choice', () => {
    const mode = toConsentMode({ ...DENY_ALL, personalizedAdvertising: true })
    expect(mode.ad_user_data).toBe('granted')
    expect(mode.ad_personalization).toBe('granted')
    expect(mode.ad_storage).toBe('denied')
  })

  it('does not infer functional storage from analytics consent', () => {
    const mode = toConsentMode({ ...DENY_ALL, analytics: true })
    expect(mode.functionality_storage).toBe('denied')
    expect(mode.personalization_storage).toBe('denied')
  })
})

describe('writeConsent / readConsent', () => {
  it('round-trips a decision', () => {
    writeConsent({ ...DENY_ALL, analytics: true })
    const record = readConsent()
    expect(record?.analytics).toBe(true)
    expect(record?.marketing).toBe(false)
    expect(record?.version).toBe(CONSENT_VERSION)
  })

  it('forces essential on regardless of what was passed', () => {
    writeConsent({ ...DENY_ALL, essential: false } as never)
    expect(readConsent()?.essential).toBe(true)
  })

  it('timestamps the decision', () => {
    const record = writeConsent(ACCEPT_ALL)
    expect(Number.isNaN(Date.parse(record.decidedAt))).toBe(false)
    expect(Number.isNaN(Date.parse(record.updatedAt))).toBe(false)
  })

  it('preserves the original decision time when the choice changes', () => {
    const first = writeConsent(DENY_ALL)
    const second = writeConsent(ACCEPT_ALL)
    expect(second.decidedAt).toBe(first.decidedAt)
    expect(second.updatedAt).not.toBe(undefined)
  })

  it('treats a record from an older version as absent so it is re-asked', () => {
    localStorage.setItem('avenize_consent', JSON.stringify({ ...ACCEPT_ALL, version: 1, decidedAt: 'x', updatedAt: 'x' }))
    expect(readConsent()).toBeNull()
  })

  it('treats a malformed record as absent rather than crashing', () => {
    localStorage.setItem('avenize_consent', '{not json')
    expect(readConsent()).toBeNull()
    localStorage.setItem('avenize_consent', JSON.stringify({ essential: true }))
    expect(readConsent()).toBeNull()
  })
})

describe('applyConsentMode via writeConsent', () => {
  it('pushes the mapped signals to gtag', () => {
    writeConsent({ ...DENY_ALL, analytics: true })
    expect(gtag).toHaveBeenCalledWith('consent', 'update', expect.objectContaining({
      analytics_storage: 'granted',
      ad_user_data: 'denied',
    }))
  })

  it('never throws when the tag is absent', () => {
    delete (window as unknown as { gtag?: unknown }).gtag
    expect(() => writeConsent(ACCEPT_ALL)).not.toThrow()
  })
})

describe('revocation', () => {
  it('withdraws every optional purpose', () => {
    writeConsent(ACCEPT_ALL)
    expect(hasOptionalConsent(readConsent()!)).toBe(true)
    const revoked = revokeAllConsent()
    expect(hasOptionalConsent(revoked)).toBe(false)
    expect(readConsent()?.analytics).toBe(false)
    expect(readConsent()?.personalizedAdvertising).toBe(false)
  })

  it('pushes denied signals on revocation', () => {
    writeConsent(ACCEPT_ALL)
    gtag.mockClear()
    revokeAllConsent()
    expect(gtag).toHaveBeenCalledWith('consent', 'update', {
      analytics_storage: 'denied',
      ad_storage: 'denied',
      ad_user_data: 'denied',
      ad_personalization: 'denied',
      functionality_storage: 'denied',
      personalization_storage: 'denied',
    })
  })
})
