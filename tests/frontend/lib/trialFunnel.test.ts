/**
 * trial_started funnel contract.
 *
 * WHY THIS EXISTS
 * ---------------
 * §46 requires a `trial_started` event. `trackTrialStarted()` has existed in
 * ga4.ts since the funnel was written but had ZERO call sites — so the trial
 * step was silently missing from the acquisition funnel and every trial looked
 * like a direct jump from onboarding to checkout.
 *
 * The signal must come from the SERVER-side trial (business_entitlements.
 * trial_started_at, set by the BEFORE INSERT trigger), never from a client
 * timer that a user can reset by clearing storage. These tests pin that
 * contract and the anti-inflation rule.
 */
import { describe, it, expect } from 'vitest'
import { shouldTrackTrialStarted } from '../../../src/lib/useEntitlement'

describe('trial_started funnel signal', () => {
  it('fires only when the server recorded a real trial start', () => {
    expect(shouldTrackTrialStarted({ trial_started_at: '2026-09-23T10:00:00Z' }, 'biz-1')).toBe(true)
  })

  it('does not fire for a plan row that never had a trial', () => {
    // A paid business has no trial; emitting trial_started for it would invent
    // a funnel step that never happened.
    expect(shouldTrackTrialStarted({ trial_started_at: null }, 'biz-1')).toBe(false)
    expect(shouldTrackTrialStarted({}, 'biz-1')).toBe(false)
    expect(shouldTrackTrialStarted(null, 'biz-1')).toBe(false)
  })

  it('does not fire without a business id (no stable dedup key)', () => {
    // Without a business id the caller cannot deduplicate, so the event would
    // be re-sent on every render and inflate the funnel. Skip instead.
    expect(shouldTrackTrialStarted({ trial_started_at: '2026-09-23T10:00:00Z' }, null)).toBe(false)
    expect(shouldTrackTrialStarted({ trial_started_at: '2026-09-23T10:00:00Z' }, undefined)).toBe(false)
    expect(shouldTrackTrialStarted({ trial_started_at: '2026-09-23T10:00:00Z' }, '')).toBe(false)
  })
})
