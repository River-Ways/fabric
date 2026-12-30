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
  }
}

interface QueuedCall { args: unknown[] }
let queue: QueuedCall[] = []
let injected = false
let initDone = false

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

/**
 * Synchronize Meta's own consent state with the visitor's current choice.
 * This is necessary when the Pixel was initialized during an earlier grant:
 * suppressing our wrapper events alone does not explicitly revoke consent
 * from the already-loaded third-party library.
 */
export function setMetaPixelConsent(granted: boolean): void {
  if (typeof window === 'undefined') return

  if (!granted) {
    // Discard application events queued while the Pixel script was loading.
    // A withdrawal must not flush previously queued events before the revoke.
    queue = []
    // Never bootstrap or load the Pixel just to communicate a denial.
    if (typeof window.fbq === 'function') window.fbq('consent', 'revoke')
    return
  }

  if (!pixelId() || !hasMarketingConsent()) return
  if (ensureInit() && typeof window.fbq === 'function') {
    window.fbq('consent', 'grant')
  }
}

function track(event: string, params?: Record<string, unknown>): void {
  if (!ensureInit()) return
  window.fbq!('track', event, params)
}

export function trackPageView(): void { track('PageView') }
export function trackViewContent(contentName: string): void { track('ViewContent', { content_name: contentName }) }
export function trackStartOnboarding(): void { track('StartOnboarding') }
export function trackPreSignupComplete(industry?: string | null, teamSize?: string | null, firstWin?: string | null): void {
  track('PreSignupComplete', { industry: industry ?? undefined, team_size: teamSize ?? undefined, first_win: firstWin ?? undefined })
}
export function trackInitiateCheckout(value: number, currency: string): void { track('InitiateCheckout', { value, currency }) }

/** Purchase — only with a server-verified successful payment verdict. */
export function trackPurchase(value: number, currency: string, dedupeKey: string): void {
  // Do not consume the purchase dedupe key until consent, a configured Pixel,
  // and an initialized tracking function are all available. A verified payment
  // may precede Pixel configuration or marketing consent in this session.
  if (!hasMarketingConsent() || !pixelId() || !ensureInit()) return
  try {
    const key = `avz_px_purchase_${dedupeKey}`
    if (window.sessionStorage.getItem(key)) return
    window.sessionStorage.setItem(key, '1')
  } catch { /* storage unavailable — fire anyway */ }
  window.fbq!('track', 'Purchase', { value, currency })
}
