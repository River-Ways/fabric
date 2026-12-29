/**
 * Meta Pixel event bridge.
 *
 * The application never loads Meta's remote script. It publishes consent and
 * marketing events to the data layer; the consent-gated GTM container owns
 * Pixel initialization and delivery. GA4 purchase events are mapped to Meta
 * by GTM so the payment return path has exactly one Purchase emitter.
 */

declare global {
  interface Window {
    dataLayer?: unknown[]
  }
}

let lastPageViewPath: string | null = null
const PUBLIC_FUNNEL_PATHS = new Set(['/pricing', '/signup', '/upgrade'])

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

function pixelId(): string | undefined {
  const value = import.meta.env.VITE_META_PIXEL_ID
  return typeof value === 'string' && value.trim().length > 0 ? value.trim() : undefined
}

export function isMetaPixelEnabled(): boolean {
  return pixelId() !== undefined
}

function publish(payload: Record<string, unknown>): boolean {
  if (typeof window === 'undefined' || !pixelId()) return false
  try {
    window.dataLayer = window.dataLayer || []
    window.dataLayer.push(payload)
    return true
  } catch {
    // A missing/broken tag manager must never affect the product journey.
    return false
  }
}

function track(event: string, params?: Record<string, unknown>): boolean {
  if (!hasMarketingConsent()) return false
  const id = pixelId()
  if (!id) return false
  return publish({
    event: 'avenizeMetaEvent',
    avenizeMarketingConsent: true,
    metaPixelId: id,
    metaEventName: event,
    metaEventParams: params ?? {},
  })
}

/**
 * Called by the consent manager on initial restore and every saved change.
 * Consent updates are local data-layer messages; GTM applies the actual
 * Meta consent grant/revoke and must not load the Pixel on a denied state.
 */
export function setMarketingConsent(granted: boolean): void {
  if (typeof window === 'undefined') return
  const id = pixelId()
  if (!id) {
    if (!granted) lastPageViewPath = null
    return
  }

  publish({
    event: 'avenizeMetaConsentUpdate',
    avenizeMarketingConsent: granted,
    metaPixelId: id,
  })

  if (!granted) {
    lastPageViewPath = null
    return
  }
  trackPageView()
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
