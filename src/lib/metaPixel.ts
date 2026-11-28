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
    fbq?: ((...args: unknown[]) => void) & { callMethod?: (...args: unknown[]) => void; queue?: unknown[]; push?: (...args: unknown[]) => void; loaded?: boolean; version?: string }
    _fbq?: Window['fbq']
  }
}

interface QueuedCall { args: unknown[] }
let queue: QueuedCall[] = []
let injected = false
let initDone = false
const pendingPurchases = new Map<string, { value: number; currency: string }>()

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
  // Consent can be withdrawn while fbevents.js is still loading. Discard the
  // pending calls instead of sending events after the visitor has revoked.
  // Clearing here also prevents a later re-grant from replaying stale events.
  if (!hasMarketingConsent()) {
    queue = []
    return
  }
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
    // Match Meta's documented queue stub: once fbevents.js attaches
    // callMethod, queued commands must be forwarded to the real dispatcher.
    // Without this hand-off the old stub keeps buffering forever and no
    // PageView/checkout/Purchase event reaches Meta.
    const fbq = ((...args: unknown[]) => {
      if (typeof fbq.callMethod === 'function') fbq.callMethod(...args)
      else enqueue(args)
    }) as NonNullable<Window['fbq']>
    fbq.queue = []; fbq.push = fbq; fbq.loaded = true; fbq.version = '2.0'
    window.fbq = fbq; window._fbq = fbq
  }
  inject(); window.fbq('init', id); initDone = true; return true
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

function sendPurchase(value: number, currency: string, dedupeKey: string): void {
  if (typeof window !== 'undefined') {
    try {
      const key = `avz_px_purchase_${dedupeKey}`
      if (window.sessionStorage.getItem(key)) return
      window.sessionStorage.setItem(key, '1')
    } catch { /* storage unavailable — fire anyway */ }
  }
  track('Purchase', { value, currency })
}

/** Purchase — only with a server-verified successful payment verdict. */
export function trackPurchase(value: number, currency: string, dedupeKey: string): void {
  // Keep verified purchases in memory while consent is undecided. The consent
  // UI emits an update event on save; grant flushes the queue, denial discards
  // it. Nothing is persisted before consent.
  if (!pixelId()) return
  if (!hasMarketingConsent()) {
    pendingPurchases.set(dedupeKey, { value, currency })
    return
  }
  sendPurchase(value, currency, dedupeKey)
}

if (typeof window !== 'undefined') {
  window.addEventListener('avenize:consent-updated', ((event: CustomEvent<{ marketing?: boolean }>) => {
    if (event.detail?.marketing !== true) {
      pendingPurchases.clear()
      return
    }
    const pending = [...pendingPurchases.entries()]
    pendingPurchases.clear()
    for (const [dedupeKey, purchase] of pending) {
      sendPurchase(purchase.value, purchase.currency, dedupeKey)
    }
  }) as EventListener)
}
