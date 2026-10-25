import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { NGN_VAT_RATE, planChargeTotalCents } from '../../supabase/functions/_shared/paymentsCore'

/**
 * The Paystack plan/mapping catalogue and the checkout must agree on the amount
 * the customer is charged. Checkout fails closed (409) when a mapping's
 * `amount_cents` is not exactly the total it is about to charge, so a catalogue
 * that writes the VAT-exclusive price turns every NGN checkout into a rejection.
 * These assertions pin the shared derivation.
 */
describe('plan charge total is derived identically for catalogue and checkout', () => {
  it('adds 7.5% VAT for NGN and nothing for USD', () => {
    expect(NGN_VAT_RATE).toBe(0.075)
    expect(planChargeTotalCents(1_500_000, 'NGN')).toBe(1_612_500)
    expect(planChargeTotalCents(11_200_000, 'NGN')).toBe(12_040_000)
    expect(planChargeTotalCents(1_500_000, 'USD')).toBe(1_500_000)
    expect(planChargeTotalCents(1_500_000, 'ngn')).toBe(1_612_500)
  })

  it('is NaN for a non-finite or non-positive base so callers fail closed', () => {
    expect(Number.isNaN(planChargeTotalCents(0, 'NGN'))).toBe(true)
    expect(Number.isNaN(planChargeTotalCents(-1, 'NGN'))).toBe(true)
    expect(Number.isNaN(planChargeTotalCents(Number.NaN, 'NGN'))).toBe(true)
  })

  it('the mapping amount equals the checkout total for every NGN tier', () => {
    const tiers = [
      ['starter', 1_500_000],
      ['team', 4_800_000],
      ['business', 11_200_000],
      ['pro', 18_600_000],
      ['scale', 38_000_000],
    ] as const
    for (const [, base] of tiers) {
      // Catalogue side (amountFor) and checkout side (totalAmountCents) both
      // resolve through planChargeTotalCents; a divergence is a 409 at checkout.
      expect(planChargeTotalCents(base, 'NGN')).toBe(base + Math.round(base * NGN_VAT_RATE))
    }
  })

  it('both edge functions derive the charge through the shared helper', () => {
    const catalogue = readFileSync(
      resolve(process.cwd(), 'supabase/functions/paystack-plan-catalog-sync/index.ts'),
      'utf8',
    )
    const checkout = readFileSync(
      resolve(process.cwd(), 'supabase/functions/subscription-management/index.ts'),
      'utf8',
    )
    // The catalogue must actually RETURN the shared derivation, not merely
    // mention it. Asserting the return expression is what makes this test fail
    // when the VAT-exclusive amount is reintroduced.
    const amountFor = catalogue.match(/function amountFor\([\s\S]*?\n\}/)
    expect(amountFor, 'amountFor must exist in the catalogue sync').not.toBeNull()
    expect(amountFor![0]).toMatch(/return planChargeTotalCents\(base, currency\)/)

    // Checkout must compute its total through the same helper.
    expect(checkout).toMatch(/totalAmountCents\s*=\s*planChargeTotalCents\(/)

    // A literal 0.075 outside the shared module reintroduces the drift.
    expect(catalogue).not.toMatch(/\*\s*0\.075/)
    expect(checkout).not.toMatch(/\*\s*0\.075/)
  })
})
