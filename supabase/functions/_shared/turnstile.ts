export type TurnstileSiteverifyResponse = {
  success?: boolean
  action?: string
  hostname?: string
  'error-codes'?: string[]
}

export async function verifyTurnstileToken(
  token: string,
  secret: string,
  remoteIp?: string | null,
  fetcher: typeof fetch = fetch,
): Promise<boolean> {
  if (!token.trim() || !secret.trim()) return false

  const body = new URLSearchParams({
    secret,
    response: token,
  })
  if (remoteIp?.trim()) body.set('remoteip', remoteIp.trim())

  try {
    const response = await fetcher('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body,
    })
    if (!response.ok) return false
    const result = await response.json() as TurnstileSiteverifyResponse
    return result.success === true
  } catch {
    return false
  }
}
