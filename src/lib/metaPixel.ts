/**
 * Meta Pixel — consent-gated marketing conversion tracking.
 *
 * The remote script is hard-blocked until affirmative marketing consent.
 * On initialization, Meta's consent API starts revoked before the pixel is
 * initialized and is granted only after the stored/user choice is confirmed.
 * Withdrawal revokes immediately and drops events still waiting in the async
 * loader queue.
 *
 * Purchase is ONLY emitted after server-verified payment success.
 * Internal /app workspace pages never fire the public marketing funnel.
 */

declare global {
  interface Window {
    fbq?: ((...args: unknown[]) => void) & {
      callMethod?: (...args: unknown[]) => void
      queue?: unknown[][]
      loaded?: boolean
      version?: string
      push?: (...args: unknown[]) => void
    }
    _fbq?: Window['fbq']
  }
}

let injected = false
let initDone = false
let lastPageViewPath: string | null = null

// Only these public acquisition routes may emit automatic PageView events.
// The consent manager is mounted globally, including inside authenticated /app.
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
  return typeof value === 'string' && value.length > 0 ? value : undefined
}

export function isMetaPixelEnabled(): boolean {
  return pixelId() !== undefined
}

/** Install the standard Meta async stub so fbevents.js can drain fbq.queue. */
function installFbqStub(): void {
  if (typeof window.fbq === 'function') return

  const fbq = ((...args: unknown[]) => {
    if (typeof fbq.callMethod === 'function') {
      fbq.callMethod.apply(fbq, args)
    } else {
      fbq.queue?.push(args)
    }
  }) as NonNullable<Window['fbq']>

  fbq.queue = []
  fbq.loaded = true
  fbq.version = '2.0'
  fbq.push = fbq
  window.fbq = fbq
  if (!window._fbq) window._fbq = fbq
}

function inject(): void {
  if (injected || typeof document === 'undefined') return
  injected = true

  const script = document.createElement('script')
  script.async = true
  script.src = 'https://connect.facebook.net/en_US/fbevents.js'
  script.onerror = () => {
    injected = false
    initDone = false
    script.remove()
    // Only remove the stub installed by this module. A successfully loaded
    // Meta function exposes callMethod and must be left intact.
    if (window.fbq && !window.fbq.callMethod) {
      delete window.fbq
      delete window._fbq
    }
  }
  document.head.appendChild(script)
}

function ensureInit(): boolean {
  const id = pixelId()
  if (!id || !hasMarketingConsent() || typeof window === 'undefined') return false
  if (initDone) return true

  installFbqStub()
  inject()

  const fbq = window.fbq
  if (typeof fbq !== 'function') return false

  // Meta recommends revoking before init on every page, then granting only
  // after affirmative marketing consent is known.
  fbq('consent', 'revoke')
  fbq('init', id)
  fbq('consent', 'grant')
  initDone = true
  return true
}

function track(event: string, params?: Record<string, unknown>): boolean {
  if (!ensureInit()) return false
  window.fbq!('track', event, params)
  return true
}

/**
 * Called by the consent manager on initial restore and every saved change.
 * A grant also records the current page view; route-level calls are deduped.
 */
export function setMarketingConsent(granted: boolean): void {
  if (typeof window === 'undefined') return

  if (!granted) {
    const fbq = window.fbq
    if (typeof fbq === 'function') {
      // If fbevents.js is still loading, remove any not-yet-sent marketing
      // events before queuing the revocation command.
      if (Array.isArray(fbq.queue)) fbq.queue.length = 0
      fbq('consent', 'revoke')
    }
    lastPageViewPath = null
    window.dispatchEvent(new CustomEvent('avenize:marketing-consent-changed', { detail: { granted: false } }))
    return
  }

  const wasInitialized = initDone
  if (!ensureInit()) return
  // ensureInit sends revoke -> init -> grant on first initialization.
  // A later re-consent after withdrawal needs a fresh grant.
  if (wasInitialized && typeof window.fbq === 'function') {
    window.fbq('consent', 'grant')
  }
  trackPageView()
  window.dispatchEvent(new CustomEvent('avenize:marketing-consent-changed', { detail: { granted: true } }))
}

export function trackPageView(): void {
  if (typeof window === 'undefined') return
  const path = window.location.pathname
  if (!PUBLIC_FUNNEL_PATHS.has(path)) return
  if (lastPageViewPath === path) return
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
export function trackPurchase(value: number, currency: string, dedupeKey: string): boolean {
  // Do not consume the purchase dedupe key unless both consent and a Pixel ID
  // are present. A later permitted event must not be suppressed by an earlier
  // no-op attempt.
  if (!isMetaPixelEnabled() || !hasMarketingConsent()) return false

  if (typeof window !== 'undefined') {
    try {
      const key = `avz_px_purchase_${dedupeKey}`
      if (window.sessionStorage.getItem(key)) return true
    } catch {
      // Storage unavailable — the server-verified purchase may still be sent.
    }
  }
  // Consent may be withdrawn between the initial eligibility check and the
  // sessionStorage dedupe lookup. Re-check immediately before enqueueing.
  if (!hasMarketingConsent()) return false

  const tracked = track('Purchase', { value, currency })
  if (tracked && typeof window !== 'undefined') {
    try {
      window.sessionStorage.setItem(`avz_px_purchase_${dedupeKey}`, '1')
    } catch {
      // Storage unavailable — in-memory/server verification still dedupes this attempt.
    }
  }
  return tracked
}
