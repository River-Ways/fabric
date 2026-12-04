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

export async function startPlanCheckout(planCode: string, billingCycle: 'monthly' | 'yearly', currency: CheckoutCurrency, businessId: string): Promise<CheckoutStart> {
  if (!businessId) throw new Error('Choose an active workspace before starting checkout.')
  const provider = checkoutProviderForCurrency(currency)
  const functionName = provider === 'paddle' ? 'paddle-checkout' : 'subscription-management'
  const requestBody = provider === 'paddle'
    ? {
        business_id: businessId,
        planCode,
        billingCycle,
        attribution: attributionPayload(),
        nativeApp: Capacitor.isNativePlatform(),
      }
    : {
        action: 'createCheckout',
        business_id: businessId,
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
    if (verdict.status === 'success' && verdict.amountCents != null && verdict.currency && !trackedSuccessfulPayments.has(verdict.reference)) {
      trackedSuccessfulPayments.add(verdict.reference)
      trackMetaPurchase(verdict.amountCents / 100, verdict.currency, verdict.reference)
      trackGaPurchase({ transactionId: verdict.reference, value: verdict.amountCents / 100, currency: verdict.currency, plan: verdict.planCode, billingCycle: verdict.billingCycle })
      trackPaymentVerified({ transactionId: verdict.reference, provider, value: verdict.amountCents / 100, currency: verdict.currency })
      if (verdict.planCode) trackSubscriptionStarted({ transactionId: verdict.reference, plan: verdict.planCode, billingCycle: verdict.billingCycle, value: verdict.amountCents / 100, currency: verdict.currency })
    }
    return verdict
  } catch {
    return null
  }
}

export async function cancelSubscriptionAtPeriodEnd(businessId: string): Promise<{ ok: boolean; message: string }> {
  if (!businessId) return { ok: false, message: 'Choose an active workspace before managing billing' }
  try {
    const data = await callPaymentFunction<{ message?: string }>('subscription-management', { action: 'cancel', business_id: businessId })
    return { ok: true, message: data?.message || 'Subscription will cancel at the end of the paid period' }
  } catch (error) {
    return { ok: false, message: error instanceof Error ? error.message : 'Could not cancel the subscription' }
  }
}
