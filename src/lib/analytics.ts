/**
 * Optional PostHog-compatible event transport.
 *
 * No SDK dependency is required. If VITE_POSTHOG_KEY is absent this is a no-op.
 * The public project key is safe to expose in browser code; no secret is stored here.
 */
const apiHost = (import.meta.env.VITE_POSTHOG_HOST || 'https://us.i.posthog.com').replace(/\/$/, '')
const projectKey = import.meta.env.VITE_POSTHOG_KEY as string | undefined

export function track(event: string, properties: Record<string, unknown> = {}): void {
  if (!projectKey || typeof window === 'undefined') return

  void fetch(`${apiHost}/capture/`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    keepalive: true,
    body: JSON.stringify({
      api_key: projectKey,
      event,
      properties: {
        ...properties,
        $current_url: window.location.href,
        $pathname: window.location.pathname,
      },
    }),
  }).catch(() => {
    // Analytics must never affect product behaviour.
  })
}

export const productEvents = {
  onboardingStarted: () => track('onboarding_started'),
  onboardingCompleted: () => track('onboarding_completed'),
  signupStarted: () => track('signup_started'),
  signupCompleted: () => track('signup_completed'),
  businessCreated: (businessId?: string) => track('business_created', businessId ? { business_id: businessId } : {}),
  activationCompleted: () => track('activation_completed'),
  pricingViewed: () => track('pricing_viewed'),
  checkoutStarted: (plan?: string) => track('checkout_started', plan ? { plan } : {}),
  paymentCompleted: (reference?: string) => track('payment_completed', reference ? { reference } : {}),
  subscriptionActivated: (plan?: string) => track('subscription_activated', plan ? { plan } : {}),
  leadCreated: () => track('lead_created'),
  requestCreated: () => track('request_created'),
  quoteCreated: () => track('quote_created'),
  quoteAccepted: () => track('quote_accepted'),
  orderCreated: () => track('order_created'),
  revenueRecorded: () => track('revenue_recorded'),
}
