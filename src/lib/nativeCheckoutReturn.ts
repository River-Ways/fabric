// Payment round-trip for the native (Capacitor) shells.
//
// The browser cannot complete an external payment and then return to the app
// on its own: Paystack redirects to the callback URL we hand it, and on
// Android/iOS Capacitor sends any URL whose origin is not the app origin to
// the system browser. The callback page hands the user back to this app using
// a fixed custom-scheme destination.
//
// Trust: the deep link carries only an opaque provider reference. Nothing in
// it is trusted — the app always re-verifies server-side through the provider
// verification endpoint with the caller's own JWT.

export const NATIVE_CHECKOUT_SCHEME = 'com.avenize.app'
export const NATIVE_CHECKOUT_HOST = 'checkout'
export const NATIVE_CHECKOUT_PATH = '/return'
export const NATIVE_RETURN_FLAG = 'nativeReturn'

const PENDING_KEY = 'avenize-pending-checkout'
const PENDING_TTL_MS = 30 * 60 * 1000
const CHECKOUT_REFERENCE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/

export interface PendingCheckout {
  reference: string
  startedAt: number
}

/** Accept only provider references; reject URL syntax, whitespace and path separators. */
export function isValidCheckoutReference(value: string): boolean {
  return CHECKOUT_REFERENCE.test(value)
}

/** Return the validated opaque reference from the HTTPS callback query. */
export function getNativeHandoffReference(search: string): string | null {
  const params = new URLSearchParams(search)
  const flags = params.getAll(NATIVE_RETURN_FLAG)
  const references = params.getAll('reference')
  if (flags.length !== 1 || flags[0] !== '1' || references.length !== 1) return null
  const reference = references[0]
  return isValidCheckoutReference(reference) ? reference : null
}

/** Provider is allowlisted; omitted provider preserves the historical Paystack default. */
export type CheckoutProvider = 'paystack' | 'paddle'

export function getNativeHandoffProvider(search: string): CheckoutProvider | null {
  const values = new URLSearchParams(search).getAll('provider')
  if (values.length === 0) return 'paystack'
  if (values.length !== 1 || (values[0] !== 'paystack' && values[0] !== 'paddle')) return null
  return values[0]
}

/** The deep link is assembled from a constant destination and validated values. */
export function nativeCheckoutReturnUrl(reference: string, provider: CheckoutProvider = 'paystack'): string {
  if (!isValidCheckoutReference(reference)) {
    throw new TypeError('Invalid checkout reference')
  }
  if (provider !== 'paystack' && provider !== 'paddle') {
    throw new TypeError('Invalid checkout provider')
  }
  const destination = new URL(`${NATIVE_CHECKOUT_SCHEME}://${NATIVE_CHECKOUT_HOST}${NATIVE_CHECKOUT_PATH}`)
  destination.searchParams.set('reference', reference)
  if (provider === 'paddle') destination.searchParams.set('provider', provider)
  return destination.toString()
}

function parseCheckoutReturnDetails(url: string): { reference: string; provider: CheckoutProvider } | null {
  try {
    const parsed = new URL(url)
    const references = parsed.searchParams.getAll('reference')
    const providers = parsed.searchParams.getAll('provider')
    const isCustomScheme =
      parsed.protocol === `${NATIVE_CHECKOUT_SCHEME}:` &&
      parsed.host === NATIVE_CHECKOUT_HOST &&
      parsed.pathname === NATIVE_CHECKOUT_PATH &&
      !parsed.username &&
      !parsed.password &&
      !parsed.port &&
      references.length === 1 &&
      providers.length <= 1 &&
      !parsed.hash &&
      [...parsed.searchParams.keys()].every((key) => key === 'reference' || key === 'provider')
    const provider = providers.length === 0 ? 'paystack' : providers[0]
    if (!isCustomScheme || !isValidCheckoutReference(references[0]) ||
        (provider !== 'paystack' && provider !== 'paddle')) return null
    return { reference: references[0], provider }
  } catch {
    return null
  }
}

/** Extract a valid reference from our exact custom-scheme callback only. */
export function parseCheckoutReturn(url: string): string | null {
  return parseCheckoutReturnDetails(url)?.reference ?? null
}

/** Return only the fixed authenticated billing route for a validated deep link. */
export function nativeCheckoutReturnPath(url: string): string | null {
  const details = parseCheckoutReturnDetails(url)
  if (!details) return null
  return `/app/subscription?provider=${details.provider}&reference=${encodeURIComponent(details.reference)}`
}

/** True when a page load is a valid native payment return. */
export function isNativeHandoffReturn(search: string): boolean {
  return getNativeHandoffReference(search) !== null && getNativeHandoffProvider(search) !== null
}

export function rememberPendingCheckout(reference: string): void {
  if (!isValidCheckoutReference(reference)) return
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
    if (!parsed?.reference || !isValidCheckoutReference(parsed.reference) || typeof parsed.startedAt !== 'number') return null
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
