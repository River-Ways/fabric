/**
 * Google Analytics 4 — acquisition and revenue funnel telemetry.
 *
 * The gtag bootstrap lives in index.html. This module only emits events when
 * that tag is present. Analytics is best-effort and never blocks product flows.
 * No PII is accepted or sent here.
 */

import { readConsent } from './consent'

declare global {
  interface Window {
    dataLayer?: unknown[]
    gtag?: (...args: unknown[]) => void
  }
}

const MEASUREMENT_ID = 'G-Y3Z19CEEP8'

/**
 * Analytics events are only emitted once the visitor has granted analytics
 * consent. Consent Mode (`analytics_storage: denied`) already suppresses
 * storage, but not sending the event at all is the stronger guarantee: an
 * unconsented visitor produces no analytics payload.
 */
function hasAnalyticsConsent(): boolean {
  return readConsent()?.analytics === true
}

function emit(event: string, params?: Record<string, unknown>): void {
  if (typeof window === 'undefined' || typeof window.gtag !== 'function') return
  if (!hasAnalyticsConsent()) return
  try {
    window.gtag('event', event, params ?? {})
  } catch {
    // Analytics must never affect the product journey.
  }
}

export function isGa4Available(): boolean {
  return typeof window !== 'undefined' && typeof window.gtag === 'function'
}

export function trackSignupStarted(): void {
  emit('signup_started')
}

export function trackSignUp(method: string = 'email'): void {
  emit('sign_up', { method })
}

export function trackLogin(method: string = 'email'): void {
  emit('login', { method })
}

export function trackBusinessCreated(): void {
  emit('business_created')
}

export function trackOnboardingComplete(): void {
  emit('onboarding_complete')
}

/** Activation = first meaningful authenticated workspace module visit. */
export function trackWorkspaceActivated(moduleKey: string): void {
  emit('workspace_activated', { module: moduleKey })
}

export function trackCheckoutStarted(input: {
  plan: string
  billingCycle: 'monthly' | 'yearly'
  value?: number
  currency?: string
}): void {
  emit('begin_checkout', {
    currency: input.currency ?? 'NGN',
    value: input.value,
    items: [{ item_id: input.plan, item_name: input.plan, item_category: 'subscription', quantity: 1 }],
    billing_cycle: input.billingCycle,
  })
}

export function trackTrialStarted(input?: {
  plan?: string | null
  billingCycle?: 'monthly' | 'yearly' | null
}): void {
  emit('trial_started', {
    plan: input?.plan ?? undefined,
    billing_cycle: input?.billingCycle ?? undefined,
  })
}

export function trackSubscriptionStarted(input: {
  transactionId: string
  plan?: string | null
  billingCycle?: 'monthly' | 'yearly' | null
  value?: number | null
  currency?: string | null
}): void {
  emit('subscription_started', {
    transaction_id: input.transactionId,
    value: input.value ?? undefined,
    currency: input.currency ?? undefined,
    items: input.plan ? [{ item_id: input.plan, item_name: input.plan, item_category: 'subscription', quantity: 1 }] : undefined,
    billing_cycle: input.billingCycle ?? undefined,
  })
}

/** Emit purchase only after server verification has returned success. */
export function trackPurchase(input: {
  transactionId: string
  value: number
  currency: string
  plan?: string | null
  billingCycle?: 'monthly' | 'yearly' | null
}): void {
  emit('purchase', {
    transaction_id: input.transactionId,
    value: input.value,
    currency: input.currency,
    items: input.plan ? [{ item_id: input.plan, item_name: input.plan, item_category: 'subscription', quantity: 1 }] : undefined,
    billing_cycle: input.billingCycle ?? undefined,
  })
}

/**
 * Payment verified by the server.
 *
 * Distinct from `purchase`: `purchase` is the revenue event, this is the
 * verification milestone. It fires only when the payment provider's own status
 * came back successful — never on a browser redirect, which proves nothing.
 */
export function trackPaymentVerified(input: {
  transactionId: string
  value?: number | null
  currency?: string | null
  plan?: string | null
}): void {
  emit('payment_verified', {
    transaction_id: input.transactionId,
    value: input.value ?? undefined,
    currency: input.currency ?? undefined,
    plan: input.plan ?? undefined,
  })
}

/**
 * Entitlement actually granted (the subscription is live and the plan's
 * features are unlocked). Fired after the entitlement read confirms access,
 * not merely after the payment succeeded — settlement and entitlement are
 * separate steps and can fail independently.
 */
export function trackEntitlementGranted(input: {
  plan: string
  transactionId?: string | null
  source?: string
}): void {
  emit('entitlement_granted', {
    plan: input.plan,
    transaction_id: input.transactionId ?? undefined,
    source: input.source ?? 'subscription',
  })
}

/**
 * Retained usage — the visitor came back and used the product again.
 *
 * Fired at most once per session per module on a *repeat* visit, so it
 * measures return usage rather than first activation (which is
 * `workspace_activated`).
 */
export function trackRetainedUsage(input: { module: string; daysSinceSignup?: number | null }): void {
  emit('retained_usage', {
    module: input.module,
    days_since_signup: input.daysSinceSignup ?? undefined,
  })
}

export { MEASUREMENT_ID }
