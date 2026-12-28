// Payment round-trip for the native (Capacitor) shells.
//
// The browser cannot complete an external payment and then return to the app
// on its own: Paystack redirects to the `callback_url` we hand it, and on
// Android/iOS Capacitor sends any URL whose origin is not the app origin to
// the *system browser* (Bridge#launchIntent). The user then pays, the browser
// lands on the callback page, and the app is never reopened — so the
// entitlement never refreshes.
//
// The fix is the standard hand-off: at checkout time we tell the server the
// caller is native, the callback URL carries `nativeReturn=1`, the web app
// detects that flag outside the native shell and bounces to our custom scheme,
// and the shell reopens on the subscription page to verify.
//
// Trust: the deep link carries only an opaque provider reference. Nothing in
// it is trusted — the app always re-verifies server-side through
// `paystack-verify` with the caller's own JWT, so a hijacked custom scheme
// gains nothing beyond triggering a re-check of the user's own transaction.

export const NATIVE_CHECKOUT_SCHEME = 'com.avenize.app'
export const NATIVE_CHECKOUT_HOST = 'checkout'
export const NATIVE_CHECKOUT_PATH = '/return'

/** Query flag the server appends to the Paystack callback URL for native callers. */
export const NATIVE_RETURN_FLAG = 'nativeReturn'

const PENDING_KEY = 'avenize-pending-checkout'
const PENDING_TTL_MS = 30 * 60 * 1000
const PAYMENT_REFERENCE_RE = /^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$/

export function isValidPaymentReference(value: unknown): value is string {
  return typeof value === 'string' && PAYMENT_REFERENCE_RE.test(value.trim())
}

export interface PendingCheckout {
  reference: string
  startedAt: number
}

/** The deep link the browser is bounced to after the provider redirect. */
export function nativeCheckoutReturnUrl(reference: string): string | null {
  const value = reference.trim()
  if (!isValidPaymentReference(value)) return null
  const target = new URL(`${NATIVE_CHECKOUT_SCHEME}://${NATIVE_CHECKOUT_HOST}${NATIVE_CHECKOUT_PATH}`)
  target.searchParams.set('reference', value)
  return target.toString()
}

/**
 * Extracts the payment reference from one of our checkout return URLs — either
 * the custom scheme (`com.avenize.app://checkout/return?reference=…`) or the
 * https callback that carries `nativeReturn=1`. Returns null for anything else.
 */
export function parseCheckoutReturn(url: string): string | null {
  try {
    const parsed = new URL(url)
    const isCustomScheme =
      parsed.protocol === `${NATIVE_CHECKOUT_SCHEME}:` &&
      parsed.host === NATIVE_CHECKOUT_HOST &&
      parsed.pathname === NATIVE_CHECKOUT_PATH
    if (!isCustomScheme) return null
    const reference = parsed.searchParams.get('reference')
    return isValidPaymentReference(reference) ? reference.trim() : null
  } catch {
    return null
  }
}

/** True when a page load is a payment return that should be handed to the app. */
export function isNativeHandoffReturn(search: string): boolean {
  const params = new URLSearchParams(search)
  return params.get(NATIVE_RETURN_FLAG) === '1' && isValidPaymentReference(params.get('reference'))
}

export function rememberPendingCheckout(reference: string): void {
  try {
    const payload: PendingCheckout = { reference, startedAt: Date.now() }
    localStorage.setItem(PENDING_KEY, JSON.stringify(payload))
  } catch {
    /* Private mode / storage disabled — the deep link is the primary path. */
  }
}

export function pendingCheckout(): PendingCheckout | null {
  try {
    const raw = localStorage.getItem(PENDING_KEY)
    if (!raw) return null
    const parsed = JSON.parse(raw) as PendingCheckout
    if (!parsed?.reference || typeof parsed.startedAt !== 'number') return null
    if (Date.now() - parsed.startedAt > PENDING_TTL_MS) return null
    return parsed
  } catch {
    return null
  }
}

export function clearPendingCheckout(): void {
  try {
    localStorage.removeItem(PENDING_KEY)
  } catch {
    /* best effort */
  }
}
