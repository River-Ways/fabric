// Client wrapper for Avenize payment rails.
// The browser never supplies a price and never decides payment success.

import { supabase } from './supabase'
import { Capacitor } from '@capacitor/core'
import { getStoredAttribution } from './attribution'
import { isMetaPixelEnabled, trackPurchase as trackMetaPurchase } from './metaPixel'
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
const pendingMetaPurchaseVerifications = new Map<string, 'paystack' | 'paddle'>()
const activeMetaPurchaseVerifications = new Set<string>()

// If payment verification succeeds before marketing consent, retry the
// server-side verification after the visitor explicitly grants consent.
// This keeps the conversion payload out of browser storage and never trusts
// a client-side checkout return as proof of payment.
if (typeof window !== 'undefined') {
  window.addEventListener('avenize:marketing-consent-changed', (event) => {
    const granted = (event as CustomEvent<{ granted?: boolean }>).detail?.granted === true
    if (!granted) {
      // Keep only the in-memory reference/provider pair so a later explicit
      // re-grant in this session can retry server-side verification.
      return
    }
    for (const [reference, provider] of pendingMetaPurchaseVerifications) {
      // Consent can be restored more than once (e.g. settings save + restore).
      // Keep at most one server verification in flight for each payment.
      if (activeMetaPurchaseVerifications.has(reference)) continue
      activeMetaPurchaseVerifications.add(reference)
      void verifyPaymentReturn(reference, provider).finally(() => {
        activeMetaPurchaseVerifications.delete(reference)
      })
    }
  })
}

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
    if (verdict.status === 'success' && verdict.amountCents != null && verdict.currency) {
      if (!trackedSuccessfulPayments.has(verdict.reference)) {
        trackedSuccessfulPayments.add(verdict.reference)
        trackGaPurchase({ transactionId: verdict.reference, value: verdict.amountCents / 100, currency: verdict.currency, plan: verdict.planCode, billingCycle: verdict.billingCycle })
        trackPaymentVerified({ transactionId: verdict.reference, provider, value: verdict.amountCents / 100, currency: verdict.currency })
        if (verdict.planCode) trackSubscriptionStarted({ transactionId: verdict.reference, plan: verdict.planCode, billingCycle: verdict.billingCycle, value: verdict.amountCents / 100, currency: verdict.currency })
      }

      if (isMetaPixelEnabled()) {
        const pixelTracked = trackMetaPurchase(verdict.amountCents / 100, verdict.currency, verdict.reference)
        if (pixelTracked) pendingMetaPurchaseVerifications.delete(verdict.reference)
        else pendingMetaPurchaseVerifications.set(verdict.reference, provider)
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
