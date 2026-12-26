// Client wrapper for Avenize payment rails.
// The browser never supplies a price and never decides payment success.

import { supabase } from './supabase'
import { Capacitor } from '@capacitor/core'
import { getStoredAttribution } from './attribution'
import { trackPurchase as trackMetaPurchase } from './metaPixel'
import { trackPurchase as trackGaPurchase, trackSubscriptionStarted, trackPaymentVerified } from './ga4'
import { rememberPendingCheckout } from './nativeCheckoutReturn'

export type CheckoutCurrency = 'NGN' | 'USD'

export interface CheckoutStart {
  reference: string
  authorizationUrl?: string
  transactionId?: string
  reused?: boolean
  currency?: CheckoutCurrency
  provider?: 'paystack' | 'paddle'
}

export type ConversionClaimState = 'claimed' | 'already_claimed' | 'not_attempted' | 'unavailable'

export interface ConversionVerdict {
  eligible: boolean
  reasons: string[]
  valueCents: number | null
  currency: string | null
  /**
   * Durable-identity outcome (F-02). Only 'claimed' may be reported: the server
   * has created the single conversion row for this payment. 'already_claimed'
   * means another tab, reload or concurrent request got there first.
   */
  claim?: ConversionClaimState
}

export interface PaymentVerdict {
  reference: string
  status: 'pending' | 'processing' | 'success' | 'failed' | 'refunded'
  providerStatus: string | null
  planCode: string | null
  billingCycle: 'monthly' | 'yearly' | null
  amountCents: number | null
  currency: string
  paidAt: string | null
  /**
   * Server-resolved Ads Gate verdict. Payment success alone never authorises a
   * purchase conversion; absence of this block is treated as "not eligible".
   */
  conversion?: ConversionVerdict | null
}

const trackedSuccessfulPayments = new Set<string>()

export function checkoutProviderForCurrency(currency: CheckoutCurrency): 'paystack' | 'paddle' {
  return currency === 'USD' ? 'paddle' : 'paystack'
}

async function callPaymentFunction<T>(functionName: string, body: Record<string, unknown>): Promise<T> {
  const { data: { session } } = await supabase.auth.getSession()
  if (!session?.access_token) throw new Error('Session expired. Please sign in again.')
  const base = import.meta.env.VITE_SUPABASE_URL as string
  const response = await fetch(`${base}/functions/v1/${functionName}`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${session.access_token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })
  let data: any = {}
  try { data = await response.json() } catch { /* handled below */ }
  if (!response.ok || data?.error) throw new Error(data?.error || `Payment service failed (${response.status})`)
  return data as T
}

function attributionPayload() {
  const stored = getStoredAttribution()
  if (!stored) return null
  const touch = (t: typeof stored.lastTouch) => ({
    ...t,
    term: t.term ?? undefined,
    content: t.content ?? undefined,
    gclid: t.gclid ?? undefined,
    fbclid: t.fbclid ?? undefined,
    ttclid: t.ttclid ?? undefined,
    msclkid: t.msclkid ?? undefined,
  })
  return {
    ...touch(stored.lastTouch),
    firstSource: stored.firstTouch.source,
    firstMedium: stored.firstTouch.medium,
    firstCampaign: stored.firstTouch.campaign,
    firstTerm: stored.firstTouch.term,
    firstContent: stored.firstTouch.content,
    firstGclid: stored.firstTouch.gclid,
    firstFbclid: stored.firstTouch.fbclid,
    firstTtclid: stored.firstTouch.ttclid,
    firstMsclkid: stored.firstTouch.msclkid,
    firstReferrer: stored.firstTouch.referrer,
    firstLandingPath: stored.firstTouch.landingPath,
  }
}

export async function startPlanCheckout(planCode: string, billingCycle: 'monthly' | 'yearly', currency: CheckoutCurrency = 'NGN'): Promise<CheckoutStart> {
  const provider = checkoutProviderForCurrency(currency)
  const functionName = provider === 'paddle' ? 'paddle-checkout' : 'subscription-management'
  const requestBody = provider === 'paddle'
    ? {
        planCode,
        billingCycle,
        attribution: attributionPayload(),
        nativeApp: Capacitor.isNativePlatform(),
      }
    : {
        action: 'createCheckout',
        planCode,
        billingCycle,
        currency,
        attribution: attributionPayload(),
        nativeApp: Capacitor.isNativePlatform(),
      }
  const data = await callPaymentFunction<CheckoutStart & { checkoutUrl?: string }>(functionName, requestBody)
  const checkoutUrl = data?.authorizationUrl || data?.checkoutUrl
  if (!checkoutUrl || !data?.reference) {
    throw new Error(`${provider === 'paddle' ? 'Paddle' : 'Paystack'} ${currency} checkout did not return a payment URL`)
  }
  if (data?.reference) rememberPendingCheckout(data.reference)
  return { ...data, authorizationUrl: checkoutUrl, provider, currency }
}

export async function verifyPaymentReturn(reference: string, provider: 'paystack' | 'paddle' = 'paystack'): Promise<PaymentVerdict | null> {
  try {
    const verdict = await callPaymentFunction<PaymentVerdict>(provider === 'paddle' ? 'paddle-verify' : 'paystack-verify', { reference })

    // Ads Gate: a purchase conversion is reported only when the SERVER resolved
    // payment, ledger and entitlement as consistent for this reference. A
    // missing verdict is not eligible — a provider success alone never converts.
    const conversion = verdict.conversion
    // Three independent conditions, all required: the payment verdict is
    // success, the server's evidence check passed, and the server claimed the
    // durable identity on this call. A missing claim is not optimistically
    // treated as claimed — that is the duplicate-reporting defect F-02 removes.
    const eligible =
      verdict.status === 'success' &&
      conversion?.eligible === true &&
      conversion.claim === 'claimed' &&
      conversion.valueCents != null &&
      Boolean(conversion.currency)

    if (eligible && !trackedSuccessfulPayments.has(verdict.reference)) {
      trackedSuccessfulPayments.add(verdict.reference)
      // Value and currency are the server's, never a local calculation.
      const value = (conversion.valueCents as number) / 100
      const currency = conversion.currency as string
      trackMetaPurchase(value, currency, verdict.reference)
      trackGaPurchase({ transactionId: verdict.reference, value, currency, plan: verdict.planCode, billingCycle: verdict.billingCycle })
      trackPaymentVerified({ transactionId: verdict.reference, provider, value, currency })
      if (verdict.planCode) trackSubscriptionStarted({ transactionId: verdict.reference, plan: verdict.planCode, billingCycle: verdict.billingCycle, value, currency })
    } else if (verdict.status === 'success' && !eligible) {
      // Observable, not silent: the payment is real but must not be reported as
      // a purchase. The fact is retained server-side in the payment ledger.
      console.warn('[ads-gate] purchase conversion suppressed', {
        reference: verdict.reference,
        claim: conversion?.claim ?? 'absent',
        reasons: conversion?.reasons ?? ['server_conversion_verdict_absent'],
      })
    }

    return verdict
  } catch {
    return null
  }
}

export async function cancelSubscriptionAtPeriodEnd(): Promise<{ ok: boolean; message: string }> {
  try {
    const data = await callPaymentFunction<{ message?: string }>('subscription-management', { action: 'cancel' })
    return { ok: true, message: data?.message || 'Subscription will cancel at the end of the paid period' }
  } catch (error) {
    return { ok: false, message: error instanceof Error ? error.message : 'Could not cancel the subscription' }
  }
}
