// Client wrapper for the Paystack payment rail.
//
// The browser NEVER decides "payment successful" — it starts a checkout
// (server sets the price), redirects to Paystack, and on return ASKS the
// server (paystack-verify) what happened. The payment_transactions ledger
// and the paystack-webhook are the source of truth.

import { supabase } from './supabase'
import { getStoredAttribution } from './attribution'
import { trackPurchase as trackMetaPurchase } from './metaPixel'
import {
  trackCheckoutStarted,
  trackPurchase as trackGaPurchase,
  trackSubscriptionStarted,
} from './ga4'

export interface CheckoutStart {
  reference: string
  authorizationUrl: string
  reused?: boolean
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
}

// A return page can verify the same reference more than once (refresh,
// navigation, or a duplicate callback). Keep analytics idempotent per tab.
const trackedSuccessfulPayments = new Set<string>()

async function callPaymentFunction<T>(functionName: string, body: Record<string, unknown>): Promise<T> {
  const { data: { session } } = await supabase.auth.getSession()
  if (!session?.access_token) throw new Error('Session expired. Please sign in again.')

  const base = import.meta.env.VITE_SUPABASE_URL as string
  const response = await fetch(`${base}/functions/v1/${functionName}`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${session.access_token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  })

  let data: any = {}
  try { data = await response.json() } catch { /* handled below */ }

  if (!response.ok || data?.error) {
    throw new Error(data?.error || `Payment service failed (${response.status})`)
  }
  return data as T
}

export async function startPlanCheckout(planCode: string, billingCycle: 'monthly' | 'yearly'): Promise<CheckoutStart> {
  const stored = getStoredAttribution()
  const attribution = stored
    ? {
        ...stored.lastTouch,
        firstSource: stored.firstTouch.source,
        firstMedium: stored.firstTouch.medium,
        firstCampaign: stored.firstTouch.campaign,
        firstReferrer: stored.firstTouch.referrer,
        firstLandingPath: stored.firstTouch.landingPath,
      }
    : null
  const data = await callPaymentFunction<CheckoutStart>('subscription-management', {
    action: 'createCheckout',
    planCode,
    billingCycle,
    attribution,
  })
  if (!data?.authorizationUrl || !data?.reference) throw new Error('Checkout did not return a payment URL')

  // The checkout event is emitted only after the server accepted the checkout
  // request and returned a real Paystack authorization URL/reference.
  trackCheckoutStarted({ plan: planCode, billingCycle })
  return data
}

export async function verifyPaymentReturn(reference: string): Promise<PaymentVerdict | null> {
  try {
    const verdict = await callPaymentFunction<PaymentVerdict>('paystack-verify', { reference })
    if (verdict.status === 'success' && verdict.amountCents != null && verdict.currency) {
      // The server remains the source of truth; this set only prevents the
      // browser from reporting the same verified transaction repeatedly.
      if (!trackedSuccessfulPayments.has(verdict.reference)) {
        trackedSuccessfulPayments.add(verdict.reference)
        trackMetaPurchase(verdict.amountCents / 100, verdict.currency, verdict.reference)
        trackGaPurchase({
          transactionId: verdict.reference,
          value: verdict.amountCents / 100,
          currency: verdict.currency,
          plan: verdict.planCode,
          billingCycle: verdict.billingCycle,
        })
        // Subscription activation is derived from the same server-verified
        // success verdict, so this event cannot fire for an unverified payment.
        if (verdict.planCode) {
          trackSubscriptionStarted({
            transactionId: verdict.reference,
            plan: verdict.planCode,
            billingCycle: verdict.billingCycle,
            value: verdict.amountCents / 100,
            currency: verdict.currency,
          })
        }
      }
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
