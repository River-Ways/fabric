// HTTP handler for the Supabase "send email" auth hook, separated from the Deno
// entrypoint so it can be exercised with real Request objects in unit tests.
// Everything with a side effect (provider, ledger) is injected.

import {
  renderHookEmails,
  verifyWebhookSignature,
  type HookPayload,
  type RenderedHookEmail,
} from './authEmailHook.ts'

export type ClaimResult = 'claimed' | 'duplicate' | 'unavailable'

export interface HandlerDeps {
  secret: Uint8Array | null
  resendKey?: string
  from?: string
  projectUrl?: string
  serviceKey?: string
  send: (message: RenderedHookEmail) => Promise<{ ok: boolean; id?: string }>
  claim: (webhookId: string, recipient: string, actionType: string | undefined) => Promise<ClaimResult>
  /** Returns false when the ledger write failed (the message may still be sent). */
  mark: (webhookId: string, recipient: string, ok: boolean, providerId?: string) => Promise<boolean>
  nowSeconds?: () => number
  log?: (event: string, detail?: Record<string, unknown>) => void
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })
}

/**
 * A token requirement depends on the action. A secure email change can carry
 * only the pending address's hash, so requiring token_hash unconditionally
 * would reject a payload the renderer handles on purpose.
 */
export function tokenStatusForPayload(payload: HookPayload): { ok: boolean; reason?: string } {
  const data = payload.email_data ?? {}
  const action = data.email_action_type
  const hasCurrent = Boolean(data.token_hash)
  const hasPending = Boolean(data.token_hash_new)
  const hasPendingAddress = Boolean(payload.user?.new_email)

  if (action === 'email_change' || action === 'email_change_current') {
    if (hasCurrent) return { ok: true }
    if (hasPending && hasPendingAddress) return { ok: true }
    return { ok: false, reason: 'email change has neither token_hash nor a usable token_hash_new' }
  }

  if (action === 'email_change_new') {
    if (hasPending || hasCurrent) return { ok: true }
    return { ok: false, reason: 'email_change_new has no token hash' }
  }

  if (!hasCurrent) return { ok: false, reason: `email_data.token_hash is missing for action ${action ?? 'unknown'}` }
  return { ok: true }
}

export function createAuthEmailHookHandler(deps: HandlerDeps) {
  const log = deps.log ?? (() => {})

  return async function handle(req: Request): Promise<Response> {
    if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

    // Fail closed and loudly: an unconfigured receiver must never report
    // success, or GoTrue will believe the mail was delivered.
    if (!deps.secret) return json({ error: 'SEND_EMAIL_HOOK_SECRET is not configured' }, 500)
    if (!deps.resendKey || !deps.from) return json({ error: 'RESEND_API_KEY / EMAIL_FROM are not configured' }, 500)
    if (!deps.projectUrl) return json({ error: 'SUPABASE_URL is not configured' }, 500)
    if (!deps.serviceKey) return json({ error: 'SUPABASE_SERVICE_ROLE_KEY is not configured' }, 500)

    const rawBody = await req.text()
    const webhookId = req.headers.get('webhook-id')
    const verdict = await verifyWebhookSignature({
      secret: deps.secret,
      id: webhookId,
      timestamp: req.headers.get('webhook-timestamp'),
      signatureHeader: req.headers.get('webhook-signature'),
      body: rawBody,
      nowSeconds: deps.nowSeconds?.(),
    })
    if (verdict !== 'ok') return json({ error: verdict }, 401)

    let payload: HookPayload
    try {
      payload = JSON.parse(rawBody) as HookPayload
    } catch {
      return json({ error: 'body is not valid JSON' }, 400)
    }

    const tokenStatus = tokenStatusForPayload(payload)
    if (!tokenStatus.ok) return json({ error: tokenStatus.reason }, 400)

    const messages = renderHookEmails(payload, deps.projectUrl)
    if (messages.length === 0) return json({ error: 'payload has no recipient address' }, 400)

    const actionType = payload.email_data?.email_action_type
    let failures = 0
    let skipped = 0
    let ledgerFailures = 0

    for (const message of messages) {
      const claim = await deps.claim(webhookId!, message.to, actionType)
      if (claim === 'duplicate') {
        skipped += 1
        continue
      }

      const result = await deps.send(message)

      if (claim === 'claimed') {
        const marked = await deps.mark(webhookId!, message.to, result.ok, result.id)
        if (!marked) {
          // The message was accepted by the provider but the ledger still says
          // "claimed". Reporting failure would make GoTrue retry and duplicate
          // a delivered email, so answer 200 and name the condition instead.
          ledgerFailures += 1
          log('ledger_write_failed', { action: actionType, delivered: result.ok })
        }
      }

      if (!result.ok) failures += 1
    }

    if (failures > 0) {
      // Only failed recipients stay retryable; sent ones are claimed, so a
      // retry cannot duplicate them.
      return json({ error: 'email provider rejected the message', failed: failures, skipped }, 502)
    }

    return json(ledgerFailures > 0 ? { skipped, ledgerWrite: 'failed' } : { skipped })
  }
}
