/**
 * Google Analytics 4 — acquisition and revenue funnel telemetry.
 *
 * The gtag bootstrap lives in index.html. This module only emits events when
 * that tag is present. Analytics is best-effort and never blocks product flows.
 * No PII is accepted or sent here.
 */

declare global {
  interface Window {
    dataLayer?: unknown[]
    gtag?: (...args: unknown[]) => void
  }
}

const MEASUREMENT_ID = 'G-Y3Z19CEEP8'

function emit(event: string, params?: Record<string, unknown>): void {
  if (typeof window === 'undefined' || typeof window.gtag !== 'function') return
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

/**
 * SPA route page view.
 *
 * gtag('config') in index.html sends exactly one page_view on first load, but
 * this is a single-page app — client-side navigations are invisible to GA4
 * without an explicit event, so every route after the first was unmeasured.
 *
 * The first call is suppressed so the config page_view is not double-counted;
 * only genuine client-side navigations are emitted. No PII is sent.
 */
let initialPageViewSuppressed = false

export function trackSpaPageView(path: string, title?: string): void {
  if (typeof window === 'undefined') return
  if (!initialPageViewSuppressed) {
    initialPageViewSuppressed = true
    return
  }
  emit('page_view', {
    page_location: window.location.href,
    page_path: path,
    page_title: title ?? document.title,
  })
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
 * The provider ledger reached a terminal success state (verified, not merely
 * initialized). Distinct from `purchase`, which is the GA4 ecommerce event:
 * this marks the server-side settlement so the payment chain is measurable
 * separately from the browser's ecommerce conversion.
 */
export function trackPaymentVerified(input: {
  transactionId: string
  provider: 'paystack' | 'paddle'
  value?: number | null
  currency?: string | null
}): void {
  emit('payment_verified', {
    transaction_id: input.transactionId,
    payment_provider: input.provider,
    value: input.value ?? undefined,
    currency: input.currency ?? undefined,
  })
}

/**
 * An entitlement actually changed — the paid capability was granted. Fires on
 * the transition into a paid plan, never on every entitlement read.
 */
export function trackEntitlementGranted(input: {
  plan: string
  previousPlan?: string | null
}) {
  emit('entitlement_granted', {
    plan: input.plan,
    previous_plan: input.previousPlan ?? undefined,
  })
}

/**
 * Retained usage — a business returning to a module on a later day than its
 * activation. Marks the difference between "signed up" and "kept using it",
 * which is the metric paid acquisition is judged on.
 */
export function trackRetainedUsage(input: { module: string; dayIndex: number }): void {
  emit('retained_usage', { module: input.module, day_index: input.dayIndex })
}

export { MEASUREMENT_ID }
