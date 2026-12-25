// Shared payment-domain logic for the Paystack edge functions.
//
// Pure TypeScript, no Deno/Node imports — the same module is unit-tested by
// vitest (tests/frontend/lib/paymentsCore.test.ts) so the tested code IS the
// deployed code (no mirror-copy drift).

export type PaymentStatus = 'pending' | 'processing' | 'success' | 'failed' | 'refunded'

export const PAYMENT_TRANSITIONS: Record<PaymentStatus, PaymentStatus[]> = {
  pending: ['processing', 'success', 'failed'],
  processing: ['success', 'failed'],
  success: ['refunded'],
  failed: [],
  refunded: [],
}

export function isPaymentTransitionAllowed(from: PaymentStatus, to: PaymentStatus): boolean {
  if (from === to) return true
  return (PAYMENT_TRANSITIONS[from] ?? []).includes(to)
}

export type BillingCycle = 'monthly' | 'yearly'

export interface CheckoutMetadata {
  business_id: string
  plan_code: string
  billing_cycle: BillingCycle
  kind: string
}

export function buildCheckoutMetadata(businessId: string, planCode: string, billingCycle: BillingCycle): CheckoutMetadata {
  return { business_id: businessId, plan_code: planCode, billing_cycle: billingCycle, kind: 'subscription_checkout' }
}

// --- Attribution (go/no-go item 9) ---
// The browser-captured UTM/referrer provenance rides along on the checkout so
// the payment_transactions ledger row carries both acquisition and re-engagement
// touches. Advisory metadata only: never price- or access-relevant. Sanitized
// server-side (allowlisted keys, string-only, length-capped) because the
// browser is an untrusted source.

export const ATTRIBUTION_KEYS = [
  'source', 'medium', 'campaign', 'term', 'content',
  'gclid', 'fbclid', 'ttclid', 'msclkid', 'referrer', 'landingPath',
  'firstSource', 'firstMedium', 'firstCampaign', 'firstTerm', 'firstContent',
  'firstGclid', 'firstFbclid', 'firstTtclid', 'firstMsclkid',
  'firstReferrer', 'firstLandingPath',
] as const

export type AttributionMetadata = Partial<Record<(typeof ATTRIBUTION_KEYS)[number], string>>

export function sanitizeAttribution(input: unknown): AttributionMetadata | null {
  if (!input || typeof input !== 'object' || Array.isArray(input)) return null
  const out: AttributionMetadata = {}
  let found = false
  for (const key of ATTRIBUTION_KEYS) {
    const raw = (input as Record<string, unknown>)[key]
    if (typeof raw !== 'string') continue
    const value = raw.trim().slice(0, 200)
    if (!value) continue
    out[key] = value
    found = true
  }
  return found ? out : null
}

export function webhookEventId(event: string, data: { id?: unknown; reference?: unknown } | undefined): string {
  const id = data?.id ?? data?.reference ?? 'unknown'
  return `${event}:${String(id)}`
}

export type PaystackEventClass = 'charge_success' | 'charge_failed' | 'ignored'

export function classifyPaystackEvent(event: unknown): PaystackEventClass {
  if (event === 'charge.success') return 'charge_success'
  if (event === 'charge.failed') return 'charge_failed'
  return 'ignored'
}

function toHex(buffer: ArrayBuffer): string {
  return Array.from(new Uint8Array(buffer)).map((b) => b.toString(16).padStart(2, '0')).join('')
}

export function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false
  let diff = 0
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i)
  return diff === 0
}

export async function verifyPaystackSignature(rawBody: string, signatureHeader: string | null, secret: string): Promise<boolean> {
  if (!signatureHeader || !secret) return false
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-512' }, false, ['sign'])
  const digest = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(rawBody))
  return constantTimeEqual(toHex(digest), signatureHeader.toLowerCase())
}

export function isAmountSufficient(providerAmountKobo: number, ledgerAmountCents: number | null): boolean {
  if (ledgerAmountCents === null || ledgerAmountCents === undefined) return false
  return providerAmountKobo >= ledgerAmountCents
}

// --- Customer-paid transaction fees ---
// When the merchant setting "Pass fees to customers" is enabled, Paystack
// charges the customer the requested amount PLUS its transaction fee. The
// provider then reports data.amount as the gross customer charge and
// data.requested_amount as the amount Avenize asked for. A reconciliation that
// compares the ledger amount against data.amount therefore rejects legitimate
// transactions; the ledger must be compared against the requested amount, with
// the gross charge only required to be at least the requested amount.

export interface ProviderReconcileAmounts {
  /** Amount Avenize asked the customer to pay (kobo/cents). */
  requestedAmount: number
  /** Gross amount Paystack charged the customer (kobo/cents). */
  chargedAmount: number
  ledgerAmountCents: number | null | undefined
  providerCurrency: string
  ledgerCurrency: string | null | undefined
}

/**
 * Verify a provider transaction settles the ledger when the customer may be
 * paying the transaction fee. The requested amount and currency must match the
 * ledger exactly; the gross charge must cover the requested amount (the excess
 * is the customer-paid fee).
 */
export function matchesLedgerWithCustomerFee(a: ProviderReconcileAmounts): boolean {
  if (a.ledgerAmountCents === null || a.ledgerAmountCents === undefined) return false
  return (
    a.requestedAmount === Number(a.ledgerAmountCents) &&
    a.chargedAmount >= a.requestedAmount &&
    a.providerCurrency === String(a.ledgerCurrency ?? '')
  )
}

// --- Test / E2E transaction classification ---
// Production gates (`scripts/e2e-production.sh`, `production_certification.py`)
// provision disposable `e2e-<stamp>@example.com` identities and drive real
// Paystack checkouts. Those transactions are real provider activity but they
// are NOT customer revenue and must never be reported as production payment
// health. Classification is evidence-based: it requires a positive E2E/test
// signal (reserved example.com identity, explicit test flag, or the
// provisioning source marker). Absence of evidence leaves a row classified as
// production — test rows are never inferred away.

const RESERVED_EXAMPLE_DOMAIN = /@(?:[a-z0-9-]+\.)*example\.(?:com|org|net)$/i

export interface PaymentTestSignals {
  providerEmail?: string | null
  metadata?: Record<string, unknown> | null
  kind?: string | null
}

/**
 * Whether a payment row is automated test / E2E activity. `example.com` is an
 * IANA-reserved, non-routable domain — a real customer cannot own such an
 * address, so an `e2e-...@example.com` initiator is durable evidence of test
 * activity rather than an inference from behaviour.
 */
export function isTestPayment(signals: PaymentTestSignals): boolean {
  const metadata = signals.metadata ?? {}
  if (metadata.test === true || metadata.is_test === true) return true
  if (typeof metadata.source === 'string' && metadata.source === 'production_e2e') return true
  if (signals.kind === 'test') return true
  const email = (signals.providerEmail ?? '').trim().toLowerCase()
  if (!email) return false
  return RESERVED_EXAMPLE_DOMAIN.test(email)
}

/** SQL predicate mirroring isTestPayment and the payment_is_e2e_test() function. */
export const SQL_IS_E2E_TEST = `(
  coalesce(metadata->>'test','') in ('true','t') or
  coalesce(metadata->>'is_test','') in ('true','t') or
  coalesce(metadata->>'source','') = 'production_e2e' or
  lower(coalesce(metadata->>'payer_email', metadata->>'customer_email', '')) ~ '@([a-z0-9-]+\\.)*example\\.(com|org|net)$'
)`

export function nextBillingDate(fromIso: string, cycle: BillingCycle): string {
  const d = new Date(fromIso)
  if (cycle === 'yearly') d.setFullYear(d.getFullYear() + 1)
  else d.setMonth(d.getMonth() + 1)
  return d.toISOString()
}

// --- Ads Gate: conversion eligibility -------------------------------------
// Three separate facts decide whether a purchase conversion may be reported:
// payment verified, entitlement active, measurement permitted. This module owns
// the first two; consent is decided in the browser at the destination.
//
// A verified payment is NOT evidence of an entitlement. The browser used to
// report a purchase on payment success alone, which is the defect this contract
// removes: eligibility is resolved server-side from persisted evidence and the
// client may only obey the returned verdict.

/** Ledger kinds that represent a paid-plan purchase. An invoice payment is not. */
export const CONVERSION_ELIGIBLE_KINDS = ['subscription', 'subscription_checkout'] as const

export type ConversionBlockReason =
  | 'missing_reference'
  | 'not_a_subscription_payment'
  | 'payment_not_settled'
  | 'missing_amount_or_currency'
  | 'entitlement_missing'
  | 'entitlement_not_paid'
  | 'business_mismatch'
  | 'subscription_missing'
  | 'subscription_inactive'
  | 'plan_mismatch'
  | 'payment_not_backed_by_this_reference'
  | 'entitlement_expired'
  | 'already_reported'
  | 'already_reported_other_business'
  | 'claim_unavailable'

/**
 * Everything the decision needs, already resolved from trusted server records.
 * `null` means "the record or field is absent" and always blocks: absence of
 * evidence is never treated as evidence.
 */
export interface ConversionEvidence {
  reference: string | null
  kind: string | null
  providerStatus: string | null
  ledgerStatus: string | null
  ledgerBusinessId: string | null
  ledgerPlanCode: string | null
  ledgerCurrency: string | null
  ledgerAmountCents: number | null
  entitlementBusinessId: string | null
  entitlementPlan: string | null
  subscriptionStatus: string | null
  subscriptionPlanCode: string | null
  subscriptionLastPaymentReference: string | null
  subscriptionCurrentPeriodEnd: string | null
  nowIso: string
}

export interface ConversionVerdict {
  eligible: boolean
  /** Every condition that failed, so a blocked conversion is observable. */
  reasons: ConversionBlockReason[]
  /** Server-derived conversion value. Always null when not eligible. */
  valueCents: number | null
  currency: string | null
  /** Durable-identity outcome. The client may emit only for 'claimed'. */
  claim?: ConversionClaimState
}

export function evaluateConversionEligibility(evidence: ConversionEvidence): ConversionVerdict {
  const reasons: ConversionBlockReason[] = []
  const block = (reason: ConversionBlockReason) => {
    if (!reasons.includes(reason)) reasons.push(reason)
  }

  if (!evidence.reference) block('missing_reference')

  if (
    !evidence.kind ||
    !(CONVERSION_ELIGIBLE_KINDS as readonly string[]).includes(evidence.kind)
  ) {
    block('not_a_subscription_payment')
  }

  if (evidence.providerStatus !== 'success' || evidence.ledgerStatus !== 'success') {
    block('payment_not_settled')
  }

  if (
    evidence.ledgerAmountCents === null ||
    !Number.isFinite(evidence.ledgerAmountCents) ||
    evidence.ledgerAmountCents <= 0 ||
    !evidence.ledgerCurrency
  ) {
    block('missing_amount_or_currency')
  }

  if (!evidence.entitlementPlan) block('entitlement_missing')
  else if (evidence.entitlementPlan === 'free') block('entitlement_not_paid')

  if (!evidence.ledgerBusinessId || evidence.entitlementBusinessId !== evidence.ledgerBusinessId) {
    block('business_mismatch')
  }

  if (!evidence.subscriptionStatus) block('subscription_missing')
  else if (evidence.subscriptionStatus !== 'active') block('subscription_inactive')

  const purchasedPlan = evidence.ledgerPlanCode
  if (
    !purchasedPlan ||
    evidence.subscriptionPlanCode !== purchasedPlan ||
    evidence.entitlementPlan !== purchasedPlan
  ) {
    block('plan_mismatch')
  }

  // The entitlement must have been produced by THIS payment. A long-standing
  // subscriber who starts a second checkout must not be counted twice.
  if (!evidence.reference || evidence.subscriptionLastPaymentReference !== evidence.reference) {
    block('payment_not_backed_by_this_reference')
  }

  const periodEnd = evidence.subscriptionCurrentPeriodEnd
    ? Date.parse(evidence.subscriptionCurrentPeriodEnd)
    : Number.NaN
  const now = Date.parse(evidence.nowIso)
  if (!Number.isFinite(periodEnd) || !Number.isFinite(now) || periodEnd <= now) {
    block('entitlement_expired')
  }

  const eligible = reasons.length === 0
  return {
    eligible,
    reasons,
    valueCents: eligible ? evidence.ledgerAmountCents : null,
    currency: eligible ? evidence.ledgerCurrency : null,
  }
}

/**
 * Refund outcome (F-03).
 *
 * `apply_payment_refund` returns what it actually did. The four cases are kept
 * distinct on purpose: a partial refund and a full refund are not the same
 * business event, and collapsing them would either cut off a customer who was
 * given a goodwill credit or leave access open after the money was returned.
 */
export type RefundOutcome =
  | 'revoked'
  | 'partial_retained'
  | 'already_applied'
  | 'deferred_pre_settlement'
  | 'unknown_reference'
  | 'unavailable'

export interface RefundResult {
  applied?: boolean
  already_applied?: boolean
  reason?: string
  refund_scope?: string
  status?: string | null
  business_id?: string | null
  refunded_cents?: number | null
  ledger_status?: string | null
  entitlement_plan?: string | null
}

export function classifyRefundOutcome(result: RefundResult | null | undefined): RefundOutcome {
  if (!result || typeof result !== 'object') return 'unavailable'
  if (result.already_applied === true) return 'already_applied'
  if (result.reason === 'unknown_reference') return 'unknown_reference'
  if (result.reason === 'not_settled') return 'deferred_pre_settlement'

  if (result.applied === true) {
    if (result.refund_scope === 'partial') return 'partial_retained'
    if (result.refund_scope === 'full' || result.refund_scope === 'reversal') return 'revoked'
  }

  return 'unavailable'
}

/**
 * Settlement outcome (F-04).
 *
 * `settle_payment` returns the state it reached inside one transaction. The
 * caller must map it, never guess: a response it does not recognise is
 * 'unavailable', which fails closed rather than reporting a success it cannot
 * substantiate.
 */
export type SettlementOutcome =
  | 'settled'
  | 'already_settled'
  | 'unknown_reference'
  | 'rejected'
  | 'deferred_invoice'
  | 'unavailable'

export interface SettlementResult {
  settled?: boolean
  already_settled?: boolean
  reason?: string
  status?: string | null
  business_id?: string | null
  kind?: string | null
  plan_code?: string | null
  billing_cycle?: string | null
  subscription_status?: string | null
  entitlement_plan?: string | null
}

export function classifySettlementResult(result: SettlementResult | null | undefined): SettlementOutcome {
  if (!result || typeof result !== 'object') return 'unavailable'
  if (result.settled === true) return 'settled'
  if (result.already_settled === true) return 'already_settled'

  switch (result.reason) {
    case 'unknown_reference':
      return 'unknown_reference'
    case 'not_subscription':
      return 'deferred_invoice'
    case 'not_settleable':
      return 'rejected'
    default:
      return 'unavailable'
  }
}

/**
 * Durable identity outcome (F-02).
 *
 * 'claimed'          this call created the single conversion row — the only
 *                    state in which the browser may emit a measurement event.
 * 'already_claimed'  the identity is already spent. Another tab, a reload, a
 *                    concurrent request or an earlier visit got there first.
 * 'not_attempted'    eligibility failed, so no identity was consumed. A later
 *                    legitimate retry with the same reference can still claim.
 * 'unavailable'      the claim could not be performed (e.g. the F-02 migration
 *                    is not applied). Fail closed: no identity, no conversion.
 */
export type ConversionClaimState = 'claimed' | 'already_claimed' | 'not_attempted' | 'unavailable'

export interface ConversionClaimResult {
  claimed: boolean
  already_claimed: boolean
  business_id?: string | null
}

/**
 * Fold the durable-claim outcome into the eligibility verdict.
 *
 * Kept separate from the rules so the two decisions stay distinguishable in
 * logs and tests: "the evidence qualifies" and "this is the first time we are
 * reporting it" are different questions.
 *
 * `expectedBusinessId` lets a reference reuse across tenants be surfaced as its
 * own reason instead of being mistaken for a benign retry.
 */
export function applyConversionClaim(
  verdict: ConversionVerdict,
  claim: ConversionClaimResult | null,
  expectedBusinessId?: string | null,
): ConversionVerdict {
  if (!verdict.eligible) {
    return { ...verdict, claim: 'not_attempted' }
  }

  const blocked = (reason: ConversionBlockReason, state: ConversionClaimState): ConversionVerdict => ({
    eligible: false,
    reasons: [...verdict.reasons, reason],
    valueCents: null,
    currency: null,
    claim: state,
  })

  if (!claim) return blocked('claim_unavailable', 'unavailable')

  if (claim.already_claimed) {
    const otherBusiness =
      Boolean(expectedBusinessId) &&
      Boolean(claim.business_id) &&
      claim.business_id !== expectedBusinessId
    return blocked(
      otherBusiness ? 'already_reported_other_business' : 'already_reported',
      'already_claimed',
    )
  }

  if (!claim.claimed) return blocked('claim_unavailable', 'unavailable')

  return { ...verdict, claim: 'claimed' }
}

/** The three persisted records the decision is built from (snake_case DB shape). */
export interface ConversionSettledRecord {
  business_id?: string | null
  status?: string | null
  kind?: string | null
  plan_code?: string | null
  currency?: string | null
  amount_cents?: number | null
}

export interface ConversionEntitlementRecord {
  business_id?: string | null
  plan?: string | null
}

export interface ConversionSubscriptionRecord {
  status?: string | null
  plan_code?: string | null
  last_payment_reference?: string | null
  next_billing_date?: string | null
}

export interface ConversionRecords {
  settled: ConversionSettledRecord | null
  entitlement: ConversionEntitlementRecord | null
  subscription: ConversionSubscriptionRecord | null
}

/**
 * Adapt the persisted records into evidence and decide.
 *
 * This exists so the column mapping is covered by tests: a wiring mistake
 * (a renamed column, a missed record) would otherwise be invisible, because the
 * rules would still be correct while being fed nothing.
 */
export function evaluateConversionFromRecords(
  records: ConversionRecords,
  context: { reference: string; providerStatus: string; nowIso: string },
): ConversionVerdict {
  const settled = records.settled
  const entitlement = records.entitlement
  const subscription = records.subscription

  return evaluateConversionEligibility({
    reference: context.reference,
    kind: settled?.kind ?? null,
    providerStatus: context.providerStatus,
    ledgerStatus: settled?.status ?? null,
    ledgerBusinessId: settled?.business_id ?? null,
    ledgerPlanCode: settled?.plan_code ?? null,
    ledgerCurrency: settled?.currency ?? null,
    ledgerAmountCents:
      typeof settled?.amount_cents === 'number' && Number.isFinite(settled.amount_cents)
        ? settled.amount_cents
        : null,
    entitlementBusinessId: entitlement?.business_id ?? null,
    entitlementPlan: entitlement?.plan ?? null,
    subscriptionStatus: subscription?.status ?? null,
    subscriptionPlanCode: subscription?.plan_code ?? null,
    subscriptionLastPaymentReference: subscription?.last_payment_reference ?? null,
    subscriptionCurrentPeriodEnd: subscription?.next_billing_date ?? null,
    nowIso: context.nowIso,
  })
}

export const PLAN_DISPLAY_NAMES: Record<string, string> = {
  starter: 'Starter',
  team: 'Team',
  business: 'Business',
  pro: 'Pro',
  scale: 'Scale',
}
