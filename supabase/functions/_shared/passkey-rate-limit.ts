export type PasskeyRateLimitAction = 'passkey_challenge' | 'passkey_login'

export interface RateLimitRpcClient {
  rpc(
    name: 'consume_auth_rate_limit',
    args: {
      p_identifier: string
      p_action: PasskeyRateLimitAction
      p_max_attempts: number
      p_window_seconds: number
      p_lockout_seconds: number
    },
  ): PromiseLike<{ data: unknown; error: unknown | null }>
}

export interface PasskeyRateLimitResult {
  allowed: boolean
  status: 200 | 429 | 503
  retryAfter: number
}

export async function consumePasskeyRateLimit(
  headers: Headers,
  client: RateLimitRpcClient,
  action: PasskeyRateLimitAction,
  limits: { maxAttempts: number; windowSeconds: number; lockoutSeconds: number },
): Promise<PasskeyRateLimitResult> {
  const ip = headers.get('cf-connecting-ip')?.trim()
  if (!ip || ip.length > 64 || ip.includes(',') || /\s/.test(ip)) {
    return { allowed: false, status: 503, retryAfter: 60 }
  }

  try {
    const input = new TextEncoder().encode('avenize:passkey-ip-v1:' + ip)
    const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', input))
    const fingerprint = Array.from(digest, (byte) => byte.toString(16).padStart(2, '0')).join('')
    const { data, error } = await client.rpc('consume_auth_rate_limit', {
      p_identifier: 'passkey-ip-v1:' + fingerprint,
      p_action: action,
      p_max_attempts: limits.maxAttempts,
      p_window_seconds: limits.windowSeconds,
      p_lockout_seconds: limits.lockoutSeconds,
    })

    if (error) return { allowed: false, status: 503, retryAfter: 60 }
    const row = Array.isArray(data) ? data[0] : data
    if (!row || typeof row !== 'object' || typeof (row as { allowed?: unknown }).allowed !== 'boolean') {
      return { allowed: false, status: 503, retryAfter: 60 }
    }

    const record = row as { allowed: boolean; retry_after?: number | null }
    return {
      allowed: record.allowed,
      status: record.allowed ? 200 : 429,
      retryAfter: Math.max(1, Number(record.retry_after) || 60),
    }
  } catch {
    return { allowed: false, status: 503, retryAfter: 60 }
  }
}
