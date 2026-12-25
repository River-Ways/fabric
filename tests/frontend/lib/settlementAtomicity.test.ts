/**
 * Ads Gate F-04 — atomic settlement, controls written before the fix.
 *
 * The defect under test: `paystack-verify` and `paystack-webhook` each moved the
 * ledger to `success`, then separately upserted `business_subscriptions` in a
 * second transaction. Any failure after the ledger write left a settled payment
 * with no subscription and no entitlement — and because the ledger claim was
 * already spent, the browser-return path would never repair it. The customer
 * paid and never received access.
 *
 * These tests were written first and failed: `classifySettlementResult` did not
 * exist, and the source contracts found the direct subscription writes.
 */
import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { classifySettlementResult } from '../../../supabase/functions/_shared/paymentsCore'

const VERIFY = 'supabase/functions/paystack-verify/index.ts'
const WEBHOOK = 'supabase/functions/paystack-webhook/index.ts'

describe('F-04 — settlement outcome mapping', () => {
  it('reports a successful settlement', () => {
    expect(classifySettlementResult({ settled: true, business_id: 'biz-1' })).toBe('settled')
  })

  it('treats a repeat settlement as idempotent success, not a failure', () => {
    expect(classifySettlementResult({ settled: false, already_settled: true })).toBe('already_settled')
  })

  it('reports an unknown reference distinctly', () => {
    expect(classifySettlementResult({ settled: false, reason: 'unknown_reference' })).toBe('unknown_reference')
  })

  it('rejects a ledger row that is not settleable', () => {
    expect(
      classifySettlementResult({ settled: false, reason: 'not_settleable', status: 'failed' }),
    ).toBe('rejected')
  })

  it('defers a non-subscription settlement to the invoice path', () => {
    expect(classifySettlementResult({ settled: false, reason: 'not_subscription' })).toBe('deferred_invoice')
  })

  it('fails closed when the settlement RPC could not run', () => {
    expect(classifySettlementResult(null)).toBe('unavailable')
    expect(classifySettlementResult({ settled: false })).toBe('unavailable')
    expect(classifySettlementResult({} as never)).toBe('unavailable')
  })
})

describe('F-04 — the settlement write is a single database operation', () => {
  it.each([
    ['paystack-verify', VERIFY],
    ['paystack-webhook', WEBHOOK],
  ])('%s calls settle_payment', (_label, path) => {
    const source = readFileSync(path, 'utf8')
    expect(source).toMatch(/settle_payment/)
  })

  it.each([
    ['paystack-verify', VERIFY],
    ['paystack-webhook', WEBHOOK],
  ])('%s does not write business_subscriptions itself', (_label, path) => {
    const source = readFileSync(path, 'utf8')
    // Reading is fine; writing is the partial-state defect.
    expect(source).not.toMatch(/from\('business_subscriptions'\)\s*\.upsert/)
    expect(source).not.toMatch(/from\('business_subscriptions'\)\s*\.insert/)
    expect(source).not.toMatch(/from\('business_subscriptions'\)\s*\.update/)
  })

  it.each([
    ['paystack-verify', VERIFY],
    ['paystack-webhook', WEBHOOK],
  ])('%s does not move the ledger to success itself', (_label, path) => {
    const source = readFileSync(path, 'utf8')
    // Word-boundary anchored: `paystack_status: 'success'` in metadata is fine,
    // a settlement payload `status: 'success',` is not.
    expect(source).not.toMatch(/(?<![a-z_])status:\s*'success'\s*,/)
    expect(source).not.toMatch(/\.eq\('status',\s*'pending'\)/)
  })
})
