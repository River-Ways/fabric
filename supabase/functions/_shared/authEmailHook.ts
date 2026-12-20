// Pure logic for the Supabase "send email" auth hook.
//
// GoTrue posts a signed payload when it needs to deliver an auth email
// (confirmation, recovery, invite, magic link, email change). The receiver must
// verify the signature, build the verification URL, and send the message
// through a provider. Everything here is side-effect free so it can be
// unit-tested without a network.
//
// Contract: standardwebhooks. Signed content is `${id}.${timestamp}.${body}`,
// signed with HMAC-SHA256 using the base64 secret that follows `whsec_`.
//
// The verification link MUST be built from the Supabase project URL (the Auth
// API host that serves /auth/v1/verify). `email_data.site_url` is the project's
// configured Site URL and `redirect_to` is where the user should land AFTER the
// token is verified — neither is the Auth API host.

export interface HookUser {
  email?: string
  new_email?: string
}

export interface HookEmailData {
  token?: string
  token_hash?: string
  redirect_to?: string
  email_action_type?: string
  site_url?: string
  /** Present on a secure email change: the token for the pending address. */
  token_new?: string
  token_hash_new?: string
}

export interface HookPayload {
  user?: HookUser
  email_data?: HookEmailData
}

export interface RenderedHookEmail {
  to: string
  subject: string
  html: string
  text: string
  verifyUrl: string
}

const SIGNATURE_TOLERANCE_SECONDS = 300

export function parseHookSecret(raw: string | undefined | null): Uint8Array | null {
  if (!raw) return null
  const trimmed = raw.trim()
  // Supabase shows the secret as `v1,whsec_<base64>`. Accept the bare form too.
  const withoutPrefix = trimmed.replace(/^v1,/, '').replace(/^whsec_/, '')
  if (!withoutPrefix) return null
  try {
    const binary = atob(withoutPrefix)
    if (!binary) return null
    return Uint8Array.from(binary, (c) => c.charCodeAt(0))
  } catch {
    return null
  }
}

function timingSafeEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false
  let diff = 0
  for (let i = 0; i < a.length; i += 1) diff |= a[i] ^ b[i]
  return diff === 0
}

export async function computeSignature(secret: Uint8Array, signedContent: string): Promise<string> {
  // new Uint8Array(...) narrows Uint8Array<ArrayBufferLike> to Uint8Array<ArrayBuffer>
  // (TS 5.7+ typed-array generics vs WebCrypto BufferSource).
  const key = await crypto.subtle.importKey('raw', new Uint8Array(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'])
  const digest = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(signedContent))
  return btoa(String.fromCharCode(...new Uint8Array(digest)))
}

export interface VerifyOptions {
  secret: Uint8Array
  id: string | null
  timestamp: string | null
  signatureHeader: string | null
  body: string
  nowSeconds?: number
}

/**
 * Returns 'ok' only for a fresh, correctly signed request. Every other outcome is
 * a distinct reason so the caller can log a cause without logging the secret.
 */
export async function verifyWebhookSignature(options: VerifyOptions): Promise<
  'ok' | 'missing_headers' | 'stale_timestamp' | 'bad_signature'
> {
  const { secret, id, timestamp, signatureHeader, body } = options
  if (!id || !timestamp || !signatureHeader) return 'missing_headers'

  const timestampSeconds = Number.parseInt(timestamp, 10)
  if (!Number.isFinite(timestampSeconds)) return 'bad_signature'

  const now = options.nowSeconds ?? Math.floor(Date.now() / 1000)
  if (Math.abs(now - timestampSeconds) > SIGNATURE_TOLERANCE_SECONDS) return 'stale_timestamp'

  const expected = new TextEncoder().encode(await computeSignature(secret, `${id}.${timestamp}.${body}`))

  // The header may carry several space-separated `v1,<sig>` entries.
  for (const part of signatureHeader.split(' ')) {
    const [version, value] = part.split(',')
    if (version !== 'v1' || !value) continue
    if (timingSafeEqual(expected, new TextEncoder().encode(value))) return 'ok'
  }
  return 'bad_signature'
}

/**
 * Builds the GoTrue verification endpoint from the PROJECT url, with the
 * application url carried as redirect_to.
 */
export function buildVerifyUrl(projectUrl: string, emailData: HookEmailData, tokenHash?: string): string {
  const project = (projectUrl ?? '').replace(/\/+$/, '')
  const hash = tokenHash ?? emailData.token_hash ?? ''
  const type = emailData.email_action_type ?? ''
  const base = `${project}/auth/v1/verify?token=${encodeURIComponent(hash)}&type=${encodeURIComponent(type)}`
  const redirect = emailData.redirect_to || emailData.site_url || ''
  return redirect ? `${base}&redirect_to=${encodeURIComponent(redirect)}` : base
}

export function subjectForAction(actionType: string | undefined): string {
  switch (actionType) {
    case 'signup':
      return 'Confirm your email address'
    case 'recovery':
      return 'Reset your password'
    case 'invite':
      return "You've been invited to Avenize"
    case 'magiclink':
      return 'Your Avenize sign-in link'
    case 'email_change':
    case 'email_change_current':
    case 'email_change_new':
      return 'Confirm your new email address'
    case 'reauthentication':
      return 'Confirm it is you'
    default:
      return 'Avenize account verification'
  }
}

export function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;')
}

function buildMessage(to: string, subject: string, url: string): RenderedHookEmail {
  const safeUrl = escapeHtml(url)
  const html = [
    '<div style="font-family:system-ui,-apple-system,Segoe UI,sans-serif;line-height:1.5;color:#0B1F44">',
    `<h2 style="margin:0 0 12px">${escapeHtml(subject)}</h2>`,
    '<p style="margin:0 0 16px">Use the button below to continue. The link expires shortly and can be used once.</p>',
    `<p style="margin:0 0 24px"><a href="${safeUrl}" style="background:#0B1F44;color:#fff;padding:12px 20px;border-radius:8px;text-decoration:none;display:inline-block">Continue</a></p>`,
    '<p style="margin:0;color:#5F6368;font-size:13px">If you did not request this, you can ignore this email.</p>',
    '</div>',
  ].join('')
  const text = `${subject}\n\nContinue: ${url}\n\nIf you did not request this, you can ignore this email.`
  return { to, subject, html, text, verifyUrl: url }
}

/**
 * A secure email change needs TWO messages: one to the current address and one
 * to the pending address, each with its own token hash. Every other action is a
 * single message. Returns an empty array when there is nothing sendable, so the
 * caller fails loudly instead of reporting a delivery that did not happen.
 */
export function renderHookEmails(payload: HookPayload, projectUrl: string): RenderedHookEmail[] {
  const data = payload.email_data ?? {}
  const action = data.email_action_type
  const subject = subjectForAction(action)

  const isSecureChange =
    (action === 'email_change' || action === 'email_change_current') &&
    Boolean(data.token_hash_new) &&
    Boolean(payload.user?.new_email)

  if (isSecureChange) {
    const messages: RenderedHookEmail[] = []
    if (payload.user?.email && data.token_hash) {
      messages.push(buildMessage(payload.user.email, subject, buildVerifyUrl(projectUrl, data, data.token_hash)))
    }
    messages.push(
      buildMessage(
        payload.user!.new_email!,
        subject,
        buildVerifyUrl(projectUrl, data, data.token_hash_new),
      ),
    )
    return messages
  }

  const to = action === 'email_change_new' ? payload.user?.new_email ?? payload.user?.email : payload.user?.email
  if (!to) return []
  return [buildMessage(to, subject, buildVerifyUrl(projectUrl, data))]
}
