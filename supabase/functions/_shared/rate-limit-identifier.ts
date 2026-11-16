const encoder = new TextEncoder()

/**
 * Keyed, purpose-separated identifier for database-backed rate limiting.
 * The service-role secret is never persisted; only the HMAC output is stored.
 */
export async function hashRateLimitIdentifier(
  value: string,
  secret: string,
  purpose: 'ip' | 'email',
): Promise<string> {
  if (!value || !secret) throw new Error('Rate-limit identifier and secret are required')
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  )
  const message = encoder.encode(`avenize:security-report-rate-limit:v1:${purpose}:${value}`)
  const digest = await crypto.subtle.sign('HMAC', key, message)
  return Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('')
}
