/**
 * Ads Gate F-03 — refund and reversal integrity, controls written before the fix.
 *
 * The defect under test: no refund path existed at all. `paystack-webhook`
 * handled only `charge.success` / `charge.failed` and returned `ignored` for
 * everything else, so `refund.processed` was dropped. Nothing anywhere wrote
 * `payment_transactions.status = 'refunded'` (the transition guard allows it and
 * it was never used), and the legacy `payment_refunds` table requires a
 * `payment_id` referencing the *accounting* `payments` table, which does not
 * exist for a subscription checkout. A refunded customer therefore kept an
 * active subscription and a paid entitlement indefinitely.
 *
 * These tests failed before the change.
 */
import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { classifyRefundOutcome } from '../../../supabase/functions/_shared/paymentsCore'

const WEBHOOK = 'supabase/functions/paystack-webhook/index.ts'

describe('F-03 — refund outcome mapping', () => {
  it('reports a full refund that revoked access', () => {
    expect(
      classifyRefundOutcome({
        applied: true,
        refund_scope: 'full',
        business_id: 'biz-1',
        entitlement_plan: 'free',
      }),
    ).toBe('revoked')
  })

  it('reports a partial refund without an entitlement change', () => {
    expect(
      classifyRefundOutcome({ applied: true, refund_scope: 'partial', business_id: 'biz-1' }),
    ).toBe('partial_retained')
  })

  it('reports a reversal as revoked', () => {
    expect(
      classifyRefundOutcome({ applied: true, refund_scope: 'reversal', business_id: 'biz-1' }),
    ).toBe('revoked')
  })

  it('reports a duplicate refund as already applied, not as an error', () => {
    expect(classifyRefundOutcome({ applied: false, already_applied: true })).toBe('already_applied')
  })

  it('records a refund that arrives before settlement without changing access', () => {
    expect(
      classifyRefundOutcome({ applied: false, reason: 'not_settled', status: 'pending' }),
    ).toBe('deferred_pre_settlement')
  })

  it('reports an unknown reference distinctly', () => {
    expect(classifyRefundOutcome({ applied: false, reason: 'unknown_reference' })).toBe('unknown_reference')
  })

  it('fails closed on a response it does not recognise', () => {
    expect(classifyRefundOutcome(null)).toBe('unavailable')
    expect(classifyRefundOutcome({} as never)).toBe('unavailable')
  })
})

describe('F-03 — the webhook routes refund events', () => {
  it('accepts refund.processed', () => {
    const source = readFileSync(WEBHOOK, 'utf8')
    expect(source).toMatch(/refund\.processed/)
  })

  it('accepts dispute events as reversals', () => {
    const source = readFileSync(WEBHOOK, 'utf8')
    expect(source).toMatch(/charge\.dispute/)
  })

  it('delegates the refund decision instead of writing the ledger itself', () => {
    const source = readFileSync(WEBHOOK, 'utf8')
    expect(source).toMatch(/apply_payment_refund/)
    // A refund must never be modelled by rewriting the original payment.
    expect(source).not.toMatch(/(?<![a-z_])status:\s*'refunded'/)
  })
})
