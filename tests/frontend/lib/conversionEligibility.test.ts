/**
 * Ads Gate — conversion eligibility is a SERVER decision.
 *
 * F-01: a purchase conversion used to be emitted from payment truth alone.
 * These tests pin the decision contract that replaces it: eligibility requires
 * payment, ledger and effective entitlement to agree for the same reference and
 * business. Every failing condition is reported, so a blocked conversion is
 * observable rather than silent (OPS-07).
 *
 * The rules live in the shared edge module so the tested code is the deployed
 * code (no mirror copy).
 */
import { describe, it, expect } from 'vitest'
import {
  applyConversionClaim,
  evaluateConversionEligibility,
  evaluateConversionFromRecords,
  type ConversionEvidence,
  type ConversionVerdict,
} from '../../../supabase/functions/_shared/paymentsCore'

const NOW = '2026-12-25T12:00:00.000Z'

/** A fully consistent, eligible subscription payment. */
function eligibleEvidence(overrides: Partial<ConversionEvidence> = {}): ConversionEvidence {
  return {
    reference: 'avz_ngn_abc123',
    kind: 'subscription_checkout',
    providerStatus: 'success',
    ledgerStatus: 'success',
    ledgerBusinessId: 'biz-1',
    ledgerPlanCode: 'starter',
    ledgerCurrency: 'NGN',
    ledgerAmountCents: 1_612_500,
    entitlementBusinessId: 'biz-1',
    entitlementPlan: 'starter',
    subscriptionStatus: 'active',
    subscriptionPlanCode: 'starter',
    subscriptionLastPaymentReference: 'avz_ngn_abc123',
    subscriptionCurrentPeriodEnd: '2027-01-24T12:00:00.000Z',
    nowIso: NOW,
    ...overrides,
  }
}

describe('conversion eligibility — the payment-only case (F-01 regression)', () => {
  it('is NOT eligible when payment succeeded but no entitlement evidence exists', () => {
    // Exactly the production shape the probe reproduced: provider + ledger
    // success, nothing else. This must never convert.
    const verdict = evaluateConversionEligibility(
      eligibleEvidence({
        entitlementBusinessId: null,
        entitlementPlan: null,
        subscriptionStatus: null,
        subscriptionPlanCode: null,
        subscriptionLastPaymentReference: null,
        subscriptionCurrentPeriodEnd: null,
      }),
    )

    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('entitlement_missing')
    expect(verdict.reasons).toContain('subscription_missing')
  })

  it('never reports a value for an ineligible conversion', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ entitlementPlan: null }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.valueCents).toBeNull()
    expect(verdict.currency).toBeNull()
  })
})

describe('conversion eligibility — payment truth', () => {
  it('rejects a pending or failed provider status', () => {
    for (const providerStatus of ['pending', 'failed', 'abandoned', 'reversed', 'ongoing']) {
      const verdict = evaluateConversionEligibility(eligibleEvidence({ providerStatus }))
      expect(verdict.eligible, providerStatus).toBe(false)
      expect(verdict.reasons).toContain('payment_not_settled')
    }
  })

  it('rejects a ledger that has not settled even when the provider says success', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ ledgerStatus: 'processing' }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('payment_not_settled')
  })

  it('rejects a refunded ledger', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ ledgerStatus: 'refunded' }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('payment_not_settled')
  })

  it('does not treat an invoice payment as a subscription purchase conversion', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ kind: 'invoice' }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('not_a_subscription_payment')
  })
})

describe('conversion eligibility — entitlement truth', () => {
  it('rejects a free plan entitlement (payment without paid access)', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ entitlementPlan: 'free' }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('entitlement_not_paid')
  })

  it('rejects an inactive subscription', () => {
    for (const subscriptionStatus of ['cancelled', 'past_due', 'expired', 'trialing']) {
      const verdict = evaluateConversionEligibility(eligibleEvidence({ subscriptionStatus }))
      expect(verdict.eligible, subscriptionStatus).toBe(false)
      expect(verdict.reasons).toContain('subscription_inactive')
    }
  })

  it('rejects an entitlement belonging to a different business', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ entitlementBusinessId: 'biz-2' }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('business_mismatch')
  })

  it('rejects an entitlement for a different plan than the one paid for', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ entitlementPlan: 'scale' }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('plan_mismatch')
  })

  it('rejects a subscription that paid for a different plan', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ subscriptionPlanCode: 'business' }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('plan_mismatch')
  })

  it('rejects an entitlement not backed by THIS payment reference', () => {
    // A pre-existing paying customer who starts a second checkout that happens
    // to settle must not be counted as a second purchase.
    const verdict = evaluateConversionEligibility(
      eligibleEvidence({ subscriptionLastPaymentReference: 'avz_ngn_older' }),
    )
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('payment_not_backed_by_this_reference')
  })

  it('rejects an expired paid period', () => {
    const verdict = evaluateConversionEligibility(
      eligibleEvidence({ subscriptionCurrentPeriodEnd: '2026-12-24T12:00:00.000Z' }),
    )
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('entitlement_expired')
  })
})

describe('conversion eligibility — approved case', () => {
  it('is eligible when payment, ledger and entitlement all agree', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence())
    expect(verdict.eligible).toBe(true)
    expect(verdict.reasons).toEqual([])
    expect(verdict.valueCents).toBe(1_612_500)
    expect(verdict.currency).toBe('NGN')
  })

  it('reports every failing condition, not just the first', () => {
    const verdict = evaluateConversionEligibility(
      eligibleEvidence({
        providerStatus: 'failed',
        entitlementPlan: null,
        subscriptionStatus: null,
      }),
    )
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons.length).toBeGreaterThanOrEqual(3)
  })

  it('fails closed when the value is missing', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ ledgerAmountCents: null }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('missing_amount_or_currency')
  })

  it('fails closed when the currency is missing', () => {
    const verdict = evaluateConversionEligibility(eligibleEvidence({ ledgerCurrency: null }))
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('missing_amount_or_currency')
  })
})

describe('conversion eligibility — persisted record mapping (wiring)', () => {
  const records = {
    settled: {
      business_id: 'biz-1',
      status: 'success',
      kind: 'subscription_checkout',
      plan_code: 'starter',
      currency: 'NGN',
      amount_cents: 1_612_500,
    },
    entitlement: { business_id: 'biz-1', plan: 'starter' },
    subscription: {
      status: 'active',
      plan_code: 'starter',
      last_payment_reference: 'avz_ngn_abc123',
      next_billing_date: '2027-01-24T12:00:00.000Z',
    },
  }
  const context = { reference: 'avz_ngn_abc123', providerStatus: 'success', nowIso: NOW }

  it('maps the snake_case persisted columns onto the decision', () => {
    const verdict = evaluateConversionFromRecords(records, context)
    expect(verdict.eligible).toBe(true)
    expect(verdict.reasons).toEqual([])
    expect(verdict.valueCents).toBe(1_612_500)
    expect(verdict.currency).toBe('NGN')
  })

  it('fails closed when all three records are missing', () => {
    const verdict = evaluateConversionFromRecords(
      { settled: null, entitlement: null, subscription: null },
      context,
    )
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toEqual(
      expect.arrayContaining([
        'payment_not_settled',
        'entitlement_missing',
        'subscription_missing',
        'missing_amount_or_currency',
      ]),
    )
  })

  it('fails closed when only the payment record exists', () => {
    // The exact production shape F-01 reproduced.
    const verdict = evaluateConversionFromRecords(
      { settled: records.settled, entitlement: null, subscription: null },
      context,
    )
    expect(verdict.eligible).toBe(false)
    expect(verdict.valueCents).toBeNull()
  })

  it('ignores a non-numeric amount rather than coercing it', () => {
    const verdict = evaluateConversionFromRecords(
      { ...records, settled: { ...records.settled, amount_cents: '1612500' as unknown as number } },
      context,
    )
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('missing_amount_or_currency')
  })

  it('treats a provider failure as ineligible even with healthy records', () => {
    const verdict = evaluateConversionFromRecords(records, { ...context, providerStatus: 'failed' })
    expect(verdict.eligible).toBe(false)
    expect(verdict.reasons).toContain('payment_not_settled')
  })
})

describe('durable identity — folding the claim into the verdict (F-02)', () => {
  const eligibleVerdict = (): ConversionVerdict =>
    evaluateConversionEligibility(eligibleEvidence())

  it('keeps the conversion when this call created the identity', () => {
    const out = applyConversionClaim(eligibleVerdict(), { claimed: true, already_claimed: false }, 'biz-1')
    expect(out.eligible).toBe(true)
    expect(out.claim).toBe('claimed')
    expect(out.valueCents).toBe(1_612_500)
  })

  it('blocks and clears the value when another caller holds the identity', () => {
    const out = applyConversionClaim(
      eligibleVerdict(),
      { claimed: false, already_claimed: true, business_id: 'biz-1' },
      'biz-1',
    )
    expect(out.eligible).toBe(false)
    expect(out.claim).toBe('already_claimed')
    expect(out.reasons).toContain('already_reported')
    expect(out.valueCents).toBeNull()
    expect(out.currency).toBeNull()
  })

  it('distinguishes a cross-tenant reference reuse from a benign retry', () => {
    const out = applyConversionClaim(
      eligibleVerdict(),
      { claimed: false, already_claimed: true, business_id: 'biz-other' },
      'biz-1',
    )
    expect(out.eligible).toBe(false)
    expect(out.reasons).toContain('already_reported_other_business')
  })

  it('fails closed when the claim could not be performed', () => {
    const out = applyConversionClaim(eligibleVerdict(), null, 'biz-1')
    expect(out.eligible).toBe(false)
    expect(out.claim).toBe('unavailable')
    expect(out.reasons).toContain('claim_unavailable')
  })

  it('treats an ambiguous claim response as unavailable, never as claimed', () => {
    const out = applyConversionClaim(
      eligibleVerdict(),
      { claimed: false, already_claimed: false },
      'biz-1',
    )
    expect(out.eligible).toBe(false)
    expect(out.claim).toBe('unavailable')
  })

  it('never claims when eligibility already failed (a block must not consume identity)', () => {
    const blocked = evaluateConversionEligibility(eligibleEvidence({ entitlementPlan: null }))
    const out = applyConversionClaim(blocked, { claimed: true, already_claimed: false })
    expect(out.eligible).toBe(false)
    expect(out.claim).toBe('not_attempted')
  })
})
