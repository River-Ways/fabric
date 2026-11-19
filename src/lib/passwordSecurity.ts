const HIBP_RANGE_URL = 'https://api.pwnedpasswords.com/range/'
const HIBP_TIMEOUT_MS = 5000

export type PasswordSecurityResult =
  | { ok: true; compromised: false; count: 0 }
  | { ok: false; compromised: true; count: number }
  | { ok: false; compromised: false; unavailable: true }

async function sha1Hex(value: string): Promise<string> {
  if (!globalThis.crypto?.subtle) {
    throw new Error('Web Crypto is unavailable')
  }

  const bytes = new TextEncoder().encode(value)
  const digest = await globalThis.crypto.subtle.digest('SHA-1', bytes)
  return Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('').toUpperCase()
}

export function parsePwnedPasswordResponse(body: string, suffix: string): number {
  const target = suffix.toUpperCase()
  for (const line of body.split(/\r?\n/)) {
    const [returnedSuffix, rawCount, ...extra] = line.trim().split(':')
    if (returnedSuffix?.toUpperCase() === target) {
      if (extra.length > 0 || !/^\\d+$/.test(rawCount || '')) return -1
      const count = Number(rawCount)
      return Number.isSafeInteger(count) ? count : -1
    }
  }
  return 0
}

/**
 * Privacy-preserving compromised-password check.
 *
 * Only the first 5 characters of the SHA-1 hash are sent to HIBP.
 * The plaintext password and complete hash never leave the browser.
 * Add-Padding reduces information leakage from response size.
 *
 * This intentionally fails closed when HIBP cannot be reached so an outage
 * cannot silently remove the password-security control.
 */
export async function checkPasswordCompromised(password: string): Promise<PasswordSecurityResult> {
  if (!password) return { ok: true, compromised: false, count: 0 }

  let timeout: ReturnType<typeof globalThis.setTimeout> | undefined
  try {
    const hash = await sha1Hex(password)
    const prefix = hash.slice(0, 5)
    const suffix = hash.slice(5)
    const controller = new AbortController()
    timeout = globalThis.setTimeout(() => controller.abort(), HIBP_TIMEOUT_MS)

    const response = await fetch(`${HIBP_RANGE_URL}${prefix}`, {
      method: 'GET',
      headers: {
        Accept: 'text/plain',
        'Add-Padding': 'true',
      },
      cache: 'no-store',
      credentials: 'omit',
      referrerPolicy: 'no-referrer',
      signal: controller.signal,
    })

    if (!response.ok) {
      return { ok: false, compromised: false, unavailable: true }
    }

    const count = parsePwnedPasswordResponse(await response.text(), suffix)
    if (count < 0) return { ok: false, compromised: false, unavailable: true }
    return count > 0
      ? { ok: false, compromised: true, count }
      : { ok: true, compromised: false, count: 0 }
  } catch {
    return { ok: false, compromised: false, unavailable: true }
  } finally {
    if (timeout !== undefined) globalThis.clearTimeout(timeout)
  }
}

export function passwordSecurityMessage(result: PasswordSecurityResult): string | null {
  if (result.ok) return null
  if (result.compromised) return 'This password has appeared in known data breaches. Choose a different password.'
  return 'We could not complete the password security check. Please try again.'
}
