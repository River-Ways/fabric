/**
 * Meta Pixel event bridge — events are distributed through Google Tag Manager.
 *
 * The application never injects fbevents.js directly. It emits a typed,
 * consent-gated dataLayer event; the GTM container owns the Meta Pixel tag.
 * This keeps GA4 and Meta on one governed event-distribution layer while
 * preserving separate analytics and marketing consent.
 *
 * Purchase is ONLY emitted after server-verified payment success.
 * Internal /app workspace pages never fire the public marketing funnel.
 */

let lastPageViewPath: string | null = null

declare global {
  interface Window {
    dataLayer?: unknown[]
  }
}

// Only these public acquisition routes may emit automatic PageView events.
const PUBLIC_FUNNEL_PATHS = new Set(['/pricing', '/signup', '/upgrade'])

function pixelId(): string | undefined {
  const value = import.meta.env.VITE_META_PIXEL_ID
  return typeof value === 'string' && value.length > 0 ? value : undefined
}

function hasMarketingConsent(): boolean {
  if (typeof window === 'undefined') return false
  try {
    const raw = window.localStorage.getItem('cookie_consent')
    if (!raw) return false
    const parsed = JSON.parse(raw) as { marketing?: unknown }
    return parsed.marketing === true
  } catch {
    return false
  }
}

function dataLayer(): unknown[] | null {
  if (typeof window === 'undefined') return null
  window.dataLayer = window.dataLayer || []
  return window.dataLayer
}

export function isMetaPixelEnabled(): boolean {
  return pixelId() !== undefined
}

/** Publish the explicit consent transition for the GTM-managed Meta tag. */
export function setMarketingConsent(granted: boolean): void {
  if (typeof window === 'undefined') return
  const id = pixelId()
  if (!id) return

  const layer = dataLayer()
  if (!layer) return
  layer.push({
    event: 'avenizeMetaConsentUpdate',
    avenizeMarketingConsent: granted,
    metaPixelId: id,
  })

  if (!granted) {
    // A withdrawal cannot retract a request already sent to Meta, but it
    // prevents future events and tells the GTM tag to revoke Pixel consent.
    lastPageViewPath = null
    return
  }

  // The consent event is queued before the first permitted marketing event.
  trackPageView()
}

/** Send a Meta-standard event through the shared GTM dataLayer. */
function track(eventName: string, params?: Record<string, unknown>): boolean {
  const id = pixelId()
  if (!id || !hasMarketingConsent()) return false
  const layer = dataLayer()
  if (!layer) return false

  layer.push({
    event: 'avenizeMetaEvent',
    avenizeMarketingConsent: true,
    metaPixelId: id,
    metaEventName: eventName,
    metaEventParams: params ?? {},
  })
  return true
}

export function trackPageView(): void {
  if (typeof window === 'undefined') return
  const path = window.location.pathname
  if (!PUBLIC_FUNNEL_PATHS.has(path) || lastPageViewPath === path) return
  if (track('PageView')) lastPageViewPath = path
}

export function trackViewContent(contentName: string): void {
  track('ViewContent', { content_name: contentName })
}

export function trackStartOnboarding(): void {
  track('StartOnboarding')
}

export function trackPreSignupComplete(
  industry?: string | null,
  teamSize?: string | null,
  firstWin?: string | null,
): void {
  track('PreSignupComplete', {
    industry: industry ?? undefined,
    team_size: teamSize ?? undefined,
    first_win: firstWin ?? undefined,
  })
}

export function trackInitiateCheckout(value: number, currency: string): void {
  track('InitiateCheckout', { value, currency })
}

/** Purchase — only with a server-verified successful payment verdict. */
export function trackPurchase(value: number, currency: string, dedupeKey: string): void {
  if (!isMetaPixelEnabled() || !hasMarketingConsent()) return
  if (typeof window === 'undefined') return

  const key = `avz_px_purchase_${dedupeKey}`
  try {
    if (window.sessionStorage.getItem(key)) return
  } catch {
    // Storage unavailable — continue; the provider-verified event is valid.
  }

  if (!track('Purchase', { value, currency })) return
  try {
    window.sessionStorage.setItem(key, '1')
  } catch {
    // Storage unavailable — the event is still sent; server-side dedupe remains
    // authoritative for payment lifecycle and future Conversions API delivery.
  }
}
