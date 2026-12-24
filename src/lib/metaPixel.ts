/**
 * Meta Pixel — ad conversion tracking (go/no-go item 8).
 *
 * Gated on VITE_META_PIXEL_ID: without a pixel id every function is a
 * synchronous no-op and the fbevents.js script is never injected.
 *
 * Public funnel:
 *   PageView -> ViewContent -> StartOnboarding -> PreSignupComplete
 *     -> InitiateCheckout -> Purchase
 *
 * Purchase is ONLY emitted after server-verified payment success.
 *
 * Privacy boundary: tracking is for the public marketing funnel. Internal
 * /app workspace pages never fire the pixel.
 */

declare global {
  interface Window {
    fbq?: ((...args: unknown[]) => void) & { queue?: unknown[]; loaded?: boolean; version?: string }
    _fbq?: Window['fbq']
    __avenizeMetaPixelConfigured?: boolean
  }
}

interface QueuedCall { args: unknown[] }
let queue: QueuedCall[] = []
let injected = false
let initDone = false
let lastPageViewKey = ''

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
  return typeof value === 'string' && value.length > 0 ? value : undefined
}

export function isMetaPixelEnabled(): boolean { return pixelId() !== undefined }

if (typeof window !== 'undefined') {
  // Expose configuration presence only (never the Pixel ID) for release probes.
  window.__avenizeMetaPixelConfigured = isMetaPixelEnabled()
}

function flush(): void {
  if (typeof window === 'undefined' || typeof window.fbq !== 'function') return
  for (const call of queue) window.fbq(...call.args)
  queue = []
}

function enqueue(args: unknown[]): void {
  queue.push({ args })
  if (queue.length > 50) queue = queue.slice(-50)
}

function inject(): void {
  if (injected || typeof document === 'undefined') return
  injected = true
  const script = document.createElement('script')
  script.async = true
  script.src = 'https://connect.facebook.net/en_US/fbevents.js'
  script.onload = () => flush()
  document.head.appendChild(script)
}

function ensureInit(): boolean {
  const id = pixelId()
  if (!id || !hasMarketingConsent() || typeof window === 'undefined') return false
  if (initDone) return true
  if (typeof window.fbq !== 'function') {
    const fbq = ((...args: unknown[]) => enqueue(args)) as NonNullable<Window['fbq']>
    fbq.queue = []; fbq.loaded = true; fbq.version = '2.0'
    window.fbq = fbq; window._fbq = fbq
  }
  inject(); window.fbq('init', id); initDone = true; return true
}

function track(event: string, params?: Record<string, unknown>): void {
  if (!ensureInit()) return
  window.fbq!('track', event, params)
}

export function trackPageView(): void {
  if (!hasMarketingConsent() || !isMetaPixelEnabled() || typeof window === 'undefined') return
  const pageKey = window.location.pathname + window.location.search
  if (lastPageViewKey === pageKey) return
  lastPageViewKey = pageKey
  track('PageView')
}

if (typeof window !== 'undefined') {
  const metaWindow = window as Window & { __avenizeMetaPixelConsentListener?: EventListener }
  if (metaWindow.__avenizeMetaPixelConsentListener) {
    window.removeEventListener('avenize:consent-updated', metaWindow.__avenizeMetaPixelConsentListener)
  }
  const consentListener: EventListener = () => {
    if (hasMarketingConsent()) trackPageView()
    else lastPageViewKey = ''
  }
  metaWindow.__avenizeMetaPixelConsentListener = consentListener
  window.addEventListener('avenize:consent-updated', consentListener)
}
export function trackViewContent(contentName: string): void { track('ViewContent', { content_name: contentName }) }
export function trackStartOnboarding(): void { track('StartOnboarding') }
export function trackPreSignupComplete(industry?: string | null, teamSize?: string | null, firstWin?: string | null): void {
  track('PreSignupComplete', { industry: industry ?? undefined, team_size: teamSize ?? undefined, first_win: firstWin ?? undefined })
}
export function trackInitiateCheckout(value: number, currency: string): void { track('InitiateCheckout', { value, currency }) }

/** Purchase — only with a server-verified successful payment verdict. */
export function trackPurchase(value: number, currency: string, dedupeKey: string): void {
  // Do not consume the purchase dedupe key before consent. A payment can be
  // verified before the visitor grants marketing consent; recording the key
  // then would suppress the first permitted Purchase event.
  if (!hasMarketingConsent()) return
  if (typeof window !== 'undefined') {
    try {
      const key = `avz_px_purchase_${dedupeKey}`
      if (window.sessionStorage.getItem(key)) return
      window.sessionStorage.setItem(key, '1')
    } catch { /* storage unavailable — fire anyway */ }
  }
  track('Purchase', { value, currency })
}
