// auth-email-hook — receiver for the Supabase "send email" auth hook.
//
// GoTrue calls this when it must deliver an auth email. It replaces whatever
// endpoint is currently configured (which returns 403 and blocks signup,
// confirmation and password recovery).
//
// Contract: GoTrue POSTs a standardwebhooks-signed JSON body and expects 200
// with a JSON object. Anything else surfaces to users as "Unexpected status
// code returned from hook".
//
// Env: SEND_EMAIL_HOOK_SECRET (Authentication → Hooks, `v1,whsec_...`),
//      RESEND_API_KEY, EMAIL_FROM. SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY are
//      injected by the platform.
// Deploy with JWT verification DISABLED: GoTrue authenticates with the hook
// signature, not a user JWT.
//
// The request contract, token rules and delivery/idempotency behaviour live in
// _shared/authEmailHookHandler.ts so they are testable without Deno.

import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient, type SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseHookSecret, type RenderedHookEmail } from '../_shared/authEmailHook.ts'
import { createAuthEmailHookHandler, type ClaimResult } from '../_shared/authEmailHookHandler.ts'

const RESEND_TIMEOUT_MS = 10000

async function sendViaResend(resendKey: string, from: string, message: RenderedHookEmail): Promise<{ ok: boolean; id?: string }> {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), RESEND_TIMEOUT_MS)
  try {
    const res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: { Authorization: `Bearer ${resendKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ from, to: [message.to], subject: message.subject, html: message.html, text: message.text }),
      signal: controller.signal,
    })
    if (!res.ok) return { ok: false }
    const body = await res.json().catch(() => ({}))
    return { ok: true, id: typeof body?.id === 'string' ? body.id : undefined }
  } catch {
    return { ok: false }
  } finally {
    clearTimeout(timer)
  }
}

function ledger(admin: SupabaseClient) {
  // Service-role only table; the generated types do not know it.
  return (admin as unknown as { from: (t: string) => any }).from('auth_email_hook_deliveries')
}

async function claimDelivery(
  admin: SupabaseClient | null,
  webhookId: string,
  recipient: string,
  actionType: string | undefined,
): Promise<ClaimResult> {
  if (!admin) return 'unavailable'
  const { data, error } = await admin.rpc('claim_auth_email_hook_delivery', {
    p_webhook_id: webhookId,
    p_recipient: recipient,
    p_action_type: actionType ?? null,
  })
  if (error) {
    // Ledger not applied yet: 42883 (no function) / 42P01 (no table).
    if (error.code === '42883' || error.code === '42P01' || error.code === 'PGRST202') return 'unavailable'
    throw new Error('claim failed')
  }
  return (data as ClaimResult) ?? 'claimed'
}

async function markDelivery(
  admin: SupabaseClient | null,
  webhookId: string,
  recipient: string,
  ok: boolean,
  providerMessageId?: string,
): Promise<boolean> {
  if (!admin) return false
  for (let attempt = 0; attempt < 2; attempt += 1) {
    const { error } = await ledger(admin)
      .update({
        status: ok ? 'sent' : 'failed',
        provider_message_id: providerMessageId ?? null,
        updated_at: new Date().toISOString(),
      })
      .eq('webhook_id', webhookId)
      .eq('recipient', recipient)
    if (!error) return true
  }
  return false
}

const secret = parseHookSecret(Deno.env.get('SEND_EMAIL_HOOK_SECRET'))
const resendKey = Deno.env.get('RESEND_API_KEY')
const from = Deno.env.get('EMAIL_FROM')
const projectUrl = Deno.env.get('SUPABASE_URL')
const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
const admin = projectUrl && serviceKey ? createClient(projectUrl, serviceKey) : null

const handler = createAuthEmailHookHandler({
  secret,
  resendKey,
  from,
  projectUrl,
  serviceKey,
  send: (message) => sendViaResend(resendKey!, from!, message),
  claim: (webhookId, recipient, actionType) => claimDelivery(admin, webhookId, recipient, actionType),
  mark: (webhookId, recipient, ok, providerId) => markDelivery(admin, webhookId, recipient, ok, providerId),
  // Never log a token, an address or a secret.
  log: (event, detail) => console.error(`[auth-email-hook] ${event}`, detail ?? {}),
})

serve(handler)
