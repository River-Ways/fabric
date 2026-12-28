// Payment round-trip for the native (Capacitor) shells.
//
// Paystack/Paddle return to the HTTPS callback in the system browser. The
// browser then opens one fixed Avenize custom-scheme URL. The native shell
// recovers the pending reference from its own local storage and re-verifies
// it with the authenticated server. No provider reference is copied into a
// redirect URL or trusted from the external deep link.

export const NATIVE_CHECKOUT_SCHEME = 'com.avenize.app'
export const NATIVE_CHECKOUT_HOST = 'checkout'
export const NATIVE_CHECKOUT_PATH = '/return'
export const NATIVE_RETURN_FLAG = 'nativeReturn'

const PENDING_KEY = 'avenize-pending-checkout'
const PENDING_TTL_MS = 30 * 60 * 1000
const PAYMENT_REFERENCE_RE = /^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$/

export type CheckoutProvider = 'paystack' | 'paddle'

export interface PendingCheckout {
  reference: string
  provider: CheckoutProvider
  startedAt: number
}

export function isValidPaymentReference(value: unknown): value is string {
  return typeof value === 'string' && PAYMENT_REFERENCE_RE.test(value.trim())
}

/** The browser always opens this fixed destination; no user data enters its URL. */
export function nativeCheckoutReturnUrl(): string {
  return `${NATIVE_CHECKOUT_SCHEME}://${NATIVE_CHECKOUT_HOST}${NATIVE_CHECKOUT_PATH}`
}

/** Accept only the exact Avenize checkout callback URL. */
export function isNativeCheckoutReturnUrl(url: string): boolean {
  try {
    const parsed = new URL(url)
    return parsed.protocol === `${NATIVE_CHECKOUT_SCHEME}:` &&
      parsed.host === NATIVE_CHECKOUT_HOST &&
      parsed.pathname === NATIVE_CHECKOUT_PATH &&
      parsed.search === '' &&
      parsed.hash === ''
  } catch {
    return false
  }
}

/** True when a browser callback should be handed back to the native shell. */
export function isNativeHandoffReturn(search: string): boolean {
  const params = new URLSearchParams(search)
  return params.get(NATIVE_RETURN_FLAG) === '1' &&
    isValidPaymentReference(params.get('reference'))
}

export function rememberPendingCheckout(reference: string, provider: CheckoutProvider = 'paystack'): void {
  if (!isValidPaymentReference(reference)) return
  try {
    const payload: PendingCheckout = {
      reference: reference.trim(),
      provider,
      startedAt: Date.now(),
    }
    localStorage.setItem(PENDING_KEY, JSON.stringify(payload))
  } catch {
    /* Storage may be unavailable; the native return remains fail-closed. */
  }
}

export function pendingCheckout(): PendingCheckout | null {
  try {
    const raw = localStorage.getItem(PENDING_KEY)
    if (!raw) return null
    const parsed = JSON.parse(raw) as Partial<PendingCheckout>
    if (!isValidPaymentReference(parsed?.reference) || typeof parsed.startedAt !== 'number') return null
    if (Date.now() - parsed.startedAt > PENDING_TTL_MS || parsed.startedAt > Date.now() + 60_000) return null
    const provider: CheckoutProvider = parsed.provider === 'paddle' ? 'paddle' : 'paystack'
    return { reference: parsed.reference.trim(), provider, startedAt: parsed.startedAt }
  } catch {
    return null
  }
}

export function clearPendingCheckout(expectedReference?: string): void {
  try {
    if (expectedReference && pendingCheckout()?.reference !== expectedReference) return
    localStorage.removeItem(PENDING_KEY)
  } catch {
    /* best effort */
  }
}
