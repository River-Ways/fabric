export type TurnstileVerificationOptions = {
  token: unknown
  secret?: string
  required: boolean
  remoteIp?: string | null
  origin?: string | null
  allowedOrigins: string[]
  fetcher?: typeof fetch
}

/**
 * Verify a Cloudflare Turnstile token on the server. When enforcement is
 * enabled, missing configuration, missing tokens, origin mismatch, network
 * errors and unsuccessful siteverify responses all fail closed.
 */
export async function verifyTurnstileToken(options: TurnstileVerificationOptions): Promise<boolean> {
  const secret = options.secret?.trim()
  const token = typeof options.token === 'string' ? options.token.trim() : ''

  if (!options.required && !secret && !token) return true
  if (!secret) return !options.required
  if (!token || token.length > 2048) return !options.required

  const allowedOrigins = options.allowedOrigins
  if (options.origin && !allowedOrigins.includes(options.origin)) return false

  const allowedHosts = new Set<string>()
  for (const origin of allowedOrigins) {
    try { allowedHosts.add(new URL(origin).hostname) } catch { /* invalid config is ignored */ }
  }
  if (allowedHosts.size === 0) return false

  const body = new URLSearchParams({ secret, response: token })
  if (options.remoteIp) body.set('remoteip', options.remoteIp)

  try {
    const response = await (options.fetcher ?? fetch)(
      'https://challenges.cloudflare.com/turnstile/v0/siteverify',
      {
        method: 'POST',
        headers: { 'content-type': 'application/x-www-form-urlencoded' },
        body,
      },
    )
    if (!response.ok) return false
    const result = await response.json() as { success?: boolean; hostname?: string }
    if (result.success !== true || typeof result.hostname !== 'string') return false
    return allowedHosts.has(result.hostname)
  } catch {
    return false
  }
}
