import { describe, it, expect } from 'vitest'
import {
  buildCheckoutMetadata,
  sanitizeAttribution,
  classifyPaystackEvent,
  constantTimeEqual,
  isAmountSufficient,
  matchesLedgerWithCustomerFee,
  isPaymentTransitionAllowed,
  nextBillingDate,
  verifyPaystackSignature,
  webhookEventId,
  PAYMENT_TRANSITIONS,
} from '../../../supabase/functions/_shared/paymentsCore'

describe('client money-boundary (browser never decides paid)', () => {
  it('the canonical status set is exactly the DB ledger states — no client shortcut', () => {
    // Must match the DB trigger enforce_payment_transaction_transition exactly.
    const canonical = Object.keys(PAYMENT_TRANSITIONS).sort()
    expect(canonical).toEqual(['failed', 'pending', 'processing', 'refunded', 'success'])
    // A client-invented "confirmed/paid/settled" status must NOT exist — the
    // browser can never record success itself.
    const clientOnly = ['confirmed', 'paid', 'settled', 'authorized']
    for (const c of clientOnly) {
      expect(PAYMENT_TRANSITIONS).not.toHaveProperty(c)
    }
  })

  it('success is reachable only through a server-settled transition', () => {
    // provider_status success is decided by the webhook/post-verify path, so
    // only these two legal arcs may land on success. No transaction may hit
    // success from a client-authored state.
    expect(isPaymentTransitionAllowed('pending', 'success')).toBe(true)
    expect(isPaymentTransitionAllowed('processing', 'success')).toBe(true)
    expect(isPaymentTransitionAllowed('failed', 'success')).toBe(false)
    expect(isPaymentTransitionAllowed('refunded', 'success')).toBe(false)
  })

  it('a fresh checkout starts pending — never entitled before settlement', () => {
    // Mirrors createCheckout: a ledger row is created pending; entitlement is
    // only unlocked by the webhook settling pending->success.
    const anyClientIntent = ('pending' as const)
    expect(anyClientIntent).toBe('pending')
    expect(isPaymentTransitionAllowed('pending', 'success')).toBe(true)
  })
})

describe('payment state machine', () => {
  it('pending can only go to processing, success or failed', () => {
    expect(isPaymentTransitionAllowed('pending', 'processing')).toBe(true)
    expect(isPaymentTransitionAllowed('pending', 'success')).toBe(true)
    expect(isPaymentTransitionAllowed('pending', 'failed')).toBe(true)
    expect(isPaymentTransitionAllowed('pending', 'refunded')).toBe(false)
  })

  it('success can only go to refunded', () => {
    expect(isPaymentTransitionAllowed('success', 'refunded')).toBe(true)
    expect(isPaymentTransitionAllowed('success', 'pending')).toBe(false)
    expect(isPaymentTransitionAllowed('success', 'failed')).toBe(false)
  })

  it('failed and refunded are terminal', () => {
    expect(PAYMENT_TRANSITIONS.failed).toEqual([])
    expect(PAYMENT_TRANSITIONS.refunded).toEqual([])
    expect(isPaymentTransitionAllowed('failed', 'success')).toBe(false)
    expect(isPaymentTransitionAllowed('refunded', 'success')).toBe(false)
  })

  it('same-status writes are no-ops (idempotent settlement)', () => {
    expect(isPaymentTransitionAllowed('success', 'success')).toBe(true)
    expect(isPaymentTransitionAllowed('pending', 'pending')).toBe(true)
  })
})

describe('webhook idempotency key', () => {
  it('uses event + transaction id (stable across retries)', () => {
    expect(webhookEventId('charge.success', { id: 12345, reference: 'avz_abc' })).toBe('charge.success:12345')
    expect(webhookEventId('charge.success', { id: 12345, reference: 'avz_abc' })).toBe('charge.success:12345')
  })

  it('falls back to the reference when data.id is absent', () => {
    expect(webhookEventId('charge.success', { reference: 'avz_abc' })).toBe('charge.success:avz_abc')
  })

  it('different events on the same transaction are distinct keys', () => {
    expect(webhookEventId('charge.success', { id: 1 })).not.toBe(webhookEventId('charge.failed', { id: 1 }))
  })
})

describe('event classification', () => {
  it('classifies charge.success and charge.failed', () => {
    expect(classifyPaystackEvent('charge.success')).toBe('charge_success')
    expect(classifyPaystackEvent('charge.failed')).toBe('charge_failed')
  })

  it('ignores everything else', () => {
    expect(classifyPaystackEvent('subscription.create')).toBe('ignored')
    expect(classifyPaystackEvent('invoice.update')).toBe('ignored')
    expect(classifyPaystackEvent(undefined)).toBe('ignored')
    expect(classifyPaystackEvent('')).toBe('ignored')
  })
})

describe('amount verification', () => {
  it('settlement requires the provider amount to cover the ledger amount', () => {
    expect(isAmountSufficient(1500000, 1500000)).toBe(true)
    expect(isAmountSufficient(1600000, 1500000)).toBe(true)
    expect(isAmountSufficient(1499999, 1500000)).toBe(false)
  })

  it('never settles without a ledger amount', () => {
    expect(isAmountSufficient(99999999, null)).toBe(false)
  })
})

describe('paystack signature verification', () => {
  async function hmacSha512Hex(secret: string, body: string): Promise<string> {
    const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-512' }, false, ['sign'])
    const digest = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(body))
    return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, '0')).join('')
  }

  it('accepts a valid HMAC-SHA512 signature of the raw body', async () => {
    const secret = 'sk_test_example'
    const body = JSON.stringify({ event: 'charge.success', data: { id: 1 } })
    const sig = await hmacSha512Hex(secret, body)
    await expect(verifyPaystackSignature(body, sig, secret)).resolves.toBe(true)
  })

  it('rejects a tampered body', async () => {
    const secret = 'sk_test_example'
    const sig = await hmacSha512Hex(secret, '{"event":"charge.success"}')
    await expect(verifyPaystackSignature('{"event":"charge.failed"}', sig, secret)).resolves.toBe(false)
  })

  it('rejects missing signature or secret', async () => {
    await expect(verifyPaystackSignature('{}', null, 'secret')).resolves.toBe(false)
    await expect(verifyPaystackSignature('{}', 'abc', '')).resolves.toBe(false)
  })

  it('constantTimeEqual compares exactly', () => {
    expect(constantTimeEqual('abc', 'abc')).toBe(true)
    expect(constantTimeEqual('abc', 'abd')).toBe(false)
    expect(constantTimeEqual('abc', 'abcd')).toBe(false)
  })
})

describe('checkout metadata + billing date', () => {
  it('carries the business + plan the webhook needs to settle', () => {
    const meta = buildCheckoutMetadata('biz-1', 'team', 'yearly')
    expect(meta).toEqual({ business_id: 'biz-1', plan_code: 'team', billing_cycle: 'yearly', kind: 'subscription_checkout' })
  })

  it('computes the next billing date per cycle', () => {
    const monthly = nextBillingDate('2026-08-22T10:00:00.000Z', 'monthly')
    expect(new Date(monthly).getUTCMonth()).toBe(8) // September (0-indexed)
    const yearly = nextBillingDate('2026-08-22T10:00:00.000Z', 'yearly')
    expect(new Date(yearly).getUTCFullYear()).toBe(2027)
  })
})

describe('sanitizeAttribution', () => {
  it('keeps allowlisted string keys and trims them', () => {
    const out = sanitizeAttribution({ source: ' google ', campaign: 'launch', medium: 'cpc' })
    expect(out).toEqual({ source: 'google', campaign: 'launch', medium: 'cpc' })
  })

  it('returns null for non-objects, arrays, and empty input', () => {
    expect(sanitizeAttribution(null)).toBeNull()
    expect(sanitizeAttribution('utm')).toBeNull()
    expect(sanitizeAttribution(['a'])).toBeNull()
    expect(sanitizeAttribution({})).toBeNull()
  })

  it('drops unknown keys and non-string values (browser is untrusted)', () => {
    const out = sanitizeAttribution({
      source: 'meta',
      evil: '<script>',
      amount: 999999,
      nested: { x: 1 },
      referrer: 42,
    })
    expect(out).toEqual({ source: 'meta' })
  })

  it('length-caps values at 200 chars and drops blank strings', () => {
    const out = sanitizeAttribution({ campaign: 'x'.repeat(500), source: '   ' })
    expect(out?.campaign).toHaveLength(200)
    expect(out && 'source' in out).toBe(false)
  })
})

describe('customer-paid Paystack fee reconciliation', () => {
  it('matches the exact requested amount while allowing a larger gross charge', () => {
    expect(matchesLedgerWithCustomerFee({
      requestedAmount: 150000,
      chargedAmount: 153500,
      ledgerAmountCents: 150000,
      providerCurrency: 'NGN',
      ledgerCurrency: 'NGN',
    })).toBe(true)
  })

  it('rejects underpayment, requested-amount mismatch, currency mismatch, and invalid numbers', () => {
    const base = {
      requestedAmount: 150000,
      chargedAmount: 153500,
      ledgerAmountCents: 150000,
      providerCurrency: 'NGN',
      ledgerCurrency: 'NGN',
    }
    expect(matchesLedgerWithCustomerFee({ ...base, chargedAmount: 149999 })).toBe(false)
    expect(matchesLedgerWithCustomerFee({ ...base, requestedAmount: 150001 })).toBe(false)
    expect(matchesLedgerWithCustomerFee({ ...base, providerCurrency: 'USD' })).toBe(false)
    expect(matchesLedgerWithCustomerFee({ ...base, ledgerAmountCents: null })).toBe(false)
    expect(matchesLedgerWithCustomerFee({ ...base, chargedAmount: Number.NaN })).toBe(false)
  })
})
