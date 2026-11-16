import { hashRateLimitIdentifier } from './rate-limit-identifier.ts'

export interface SecurityReportRateLimitClient {
  rpc(
    name: 'check_edge_rate_limit',
    args: {
      p_identifier: string
      p_action: 'security_report_submit_ip' | 'security_report_submit_email'
      p_max_attempts: number
      p_window_seconds: number
    },
  ): PromiseLike<{ data: unknown; error: unknown | null }>
}

export interface SecurityReportRateLimitResult {
  allowed: boolean
  status: 200 | 429 | 503
}

export async function consumeSecurityReportRateLimit(
  headers: Headers,
  client: SecurityReportRateLimitClient,
  reporterEmail: string,
  secret: string,
): Promise<SecurityReportRateLimitResult> {
  const clientIp = headers.get('cf-connecting-ip')?.trim()
  if (!clientIp || clientIp.length > 64 || clientIp.includes(',') || /\\s/.test(clientIp)) {
    return { allowed: false, status: 503 }
  }

  try {
    const [ipIdentifier, emailIdentifier] = await Promise.all([
      hashRateLimitIdentifier(clientIp, secret, 'ip'),
      hashRateLimitIdentifier(reporterEmail, secret, 'email'),
    ])
    const [ipLimit, emailLimit] = await Promise.all([
      client.rpc('check_edge_rate_limit', {
        p_identifier: ipIdentifier,
        p_action: 'security_report_submit_ip',
        p_max_attempts: 3,
        p_window_seconds: 3600,
      }),
      client.rpc('check_edge_rate_limit', {
        p_identifier: emailIdentifier,
        p_action: 'security_report_submit_email',
        p_max_attempts: 3,
        p_window_seconds: 3600,
      }),
    ])

    if (ipLimit.error || emailLimit.error) return { allowed: false, status: 503 }
    if (ipLimit.data !== true || emailLimit.data !== true) return { allowed: false, status: 429 }
    return { allowed: true, status: 200 }
  } catch {
    return { allowed: false, status: 503 }
  }
}
