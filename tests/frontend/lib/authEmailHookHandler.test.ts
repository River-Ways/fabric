import { webcrypto } from 'node:crypto'
import { beforeAll, beforeEach, describe, expect, it } from 'vitest'
import { computeSignature, parseHookSecret } from '../../../supabase/functions/_shared/authEmailHook'
import {
  createAuthEmailHookHandler,
  tokenStatusForPayload,
  type ClaimResult,
} from '../../../supabase/functions/_shared/authEmailHookHandler'

beforeAll(() => {
  if (!globalThis.crypto?.subtle) {
    Object.defineProperty(globalThis, 'crypto', { value: webcrypto, configurable: true })
  }
})

const NOW = 1_800_000_000
const PROJECT = 'https://kgsgqvatyleetyquffya.supabase.co'
const APP = 'https://app.avenize.com'
const secret = parseHookSecret(`v1,whsec_${btoa('handler-test-secret')}`)!

interface Sent {
  to: string
  subject: string
  verifyUrl: string
}

function makeHandler(overrides: {
  claim?: ClaimResult | ((recipient: string) => ClaimResult)
  sendOk?: boolean
  markOk?: boolean
  secret?: Uint8Array | null
} = {}) {
  const sent: Sent[] = []
  const claims: string[] = []
  const marks: Array<{ recipient: string; ok: boolean }> = []
  const logs: string[] = []

  const handler = createAuthEmailHookHandler({
    secret: overrides.secret === undefined ? secret : overrides.secret,
    resendKey: 're_test',
    from: 'Avenize <auth@avenize.com>',
    projectUrl: PROJECT,
    serviceKey: 'service-key',
    nowSeconds: () => NOW,
    send: async (message) => {
      sent.push({ to: message.to, subject: message.subject, verifyUrl: message.verifyUrl })
      return overrides.sendOk === false ? { ok: false } : { ok: true, id: `pm_${sent.length}` }
    },
    claim: async (_id, recipient) => {
      claims.push(recipient)
      if (typeof overrides.claim === 'function') return overrides.claim(recipient)
      return overrides.claim ?? 'claimed'
    },
    mark: async (_id, recipient, ok) => {
      marks.push({ recipient, ok })
      return overrides.markOk === undefined ? true : overrides.markOk
    },
    log: (event) => logs.push(event),
  })

  return { handler, sent, claims, marks, logs }
}

async function signedRequest(
  payload: unknown,
  options: { id?: string; timestamp?: number; signingSecret?: Uint8Array; method?: string } = {},
): Promise<Request> {
  const body = JSON.stringify(payload)
  const id = options.id ?? 'wh_1'
  const timestamp = String(options.timestamp ?? NOW)
  const signature = await computeSignature(options.signingSecret ?? secret, `${id}.${timestamp}.${body}`)
  return new Request('https://example.test/auth-email-hook', {
    method: options.method ?? 'POST',
    headers: {
      'content-type': 'application/json',
      'webhook-id': id,
      'webhook-timestamp': timestamp,
      'webhook-signature': `v1,${signature}`,
    },
    body: options.method === 'GET' ? undefined : body,
  })
}

const signup = {
  user: { email: 'new@example.com' },
  email_data: { token_hash: 'h', email_action_type: 'signup', site_url: APP },
}

describe('tokenStatusForPayload', () => {
  it('accepts a secure email change that carries only the pending hash', () => {
    const status = tokenStatusForPayload({
      user: { email: 'old@example.com', new_email: 'new@example.com' },
      email_data: { token_hash_new: 'p', email_action_type: 'email_change' },
    })
    expect(status.ok).toBe(true)
  })

  it('rejects an email change with a pending hash but no pending address', () => {
    const status = tokenStatusForPayload({
      user: { email: 'old@example.com' },
      email_data: { token_hash_new: 'p', email_action_type: 'email_change' },
    })
    expect(status.ok).toBe(false)
  })

  it('requires token_hash for actions that are not an email change', () => {
    expect(tokenStatusForPayload({ user: { email: 'a@b.c' }, email_data: { email_action_type: 'recovery' } }).ok).toBe(false)
    expect(tokenStatusForPayload(signup).ok).toBe(true)
  })
})

describe('auth-email-hook handler (HTTP)', () => {
  let ctx: ReturnType<typeof makeHandler>
  beforeEach(() => {
    ctx = makeHandler()
  })

  it('accepts a signed signup and sends one message to the account address', async () => {
    const res = await ctx.handler(await signedRequest(signup))
    expect(res.status).toBe(200)
    expect(ctx.sent).toHaveLength(1)
    expect(ctx.sent[0].to).toBe('new@example.com')
    expect(ctx.sent[0].verifyUrl.startsWith(`${PROJECT}/auth/v1/verify`)).toBe(true)
    expect(ctx.marks).toEqual([{ recipient: 'new@example.com', ok: true }])
  })

  it('REGRESSION: delivers the pending-address-only email change the renderer supports', async () => {
    const payload = {
      user: { email: 'old@example.com', new_email: 'new@example.com' },
      email_data: { token_hash_new: 'pending-hash', email_action_type: 'email_change', site_url: APP },
    }
    const res = await ctx.handler(await signedRequest(payload))
    expect(res.status).toBe(200)
    expect(ctx.sent).toHaveLength(1)
    expect(ctx.sent[0].to).toBe('new@example.com')
    expect(ctx.sent[0].verifyUrl).toContain('token=pending-hash')
  })

  it('sends both messages for a secure email change with two tokens', async () => {
    const payload = {
      user: { email: 'old@example.com', new_email: 'new@example.com' },
      email_data: {
        token_hash: 'current-hash',
        token_hash_new: 'pending-hash',
        email_action_type: 'email_change',
        site_url: APP,
      },
    }
    const res = await ctx.handler(await signedRequest(payload))
    expect(res.status).toBe(200)
    expect(ctx.sent.map((m) => m.to).sort()).toEqual(['new@example.com', 'old@example.com'])
  })

  it('rejects a payload with no token at all', async () => {
    const res = await ctx.handler(await signedRequest({ user: { email: 'a@example.com' }, email_data: { email_action_type: 'signup' } }))
    expect(res.status).toBe(400)
    expect(ctx.sent).toHaveLength(0)
  })

  it('rejects a payload with no recipient', async () => {
    const res = await ctx.handler(await signedRequest({ email_data: { token_hash: 'h', email_action_type: 'signup' } }))
    expect(res.status).toBe(400)
    expect(ctx.sent).toHaveLength(0)
  })

  it('rejects a bad signature without sending', async () => {
    const other = parseHookSecret(btoa('a-different-secret'))!
    const res = await ctx.handler(await signedRequest(signup, { signingSecret: other }))
    expect(res.status).toBe(401)
    expect(ctx.sent).toHaveLength(0)
  })

  it('rejects a stale signature (replay)', async () => {
    const res = await ctx.handler(await signedRequest(signup, { timestamp: NOW - 3600 }))
    expect(res.status).toBe(401)
    expect(ctx.sent).toHaveLength(0)
  })

  it('fails closed when the hook secret is not configured', async () => {
    const unconfigured = makeHandler({ secret: null })
    const res = await unconfigured.handler(await signedRequest(signup))
    expect(res.status).toBe(500)
    expect(unconfigured.sent).toHaveLength(0)
  })

  it('reports a provider failure as 502 and records the attempt as failed', async () => {
    const failing = makeHandler({ sendOk: false })
    const res = await failing.handler(await signedRequest(signup))
    expect(res.status).toBe(502)
    expect(failing.marks).toEqual([{ recipient: 'new@example.com', ok: false }])
  })

  it('does not resend to a recipient whose delivery is already claimed', async () => {
    const retry = makeHandler({ claim: 'duplicate' })
    const res = await retry.handler(await signedRequest(signup))
    expect(res.status).toBe(200)
    expect(await res.json()).toEqual({ skipped: 1 })
    expect(retry.sent).toHaveLength(0)
  })

  it('resends only the recipient whose previous attempt failed', async () => {
    // The first address is already sent (duplicate), the second is retryable.
    const partial = makeHandler({
      claim: (recipient) => (recipient === 'old@example.com' ? 'duplicate' : 'claimed'),
    })
    const payload = {
      user: { email: 'old@example.com', new_email: 'new@example.com' },
      email_data: {
        token_hash: 'current-hash',
        token_hash_new: 'pending-hash',
        email_action_type: 'email_change',
        site_url: APP,
      },
    }
    const res = await partial.handler(await signedRequest(payload))
    expect(res.status).toBe(200)
    expect(partial.sent.map((m) => m.to)).toEqual(['new@example.com'])
  })

  it('still answers 200 when the ledger write fails, and names the condition', async () => {
    // The message WAS accepted by the provider. Reporting failure would make
    // GoTrue retry and send a duplicate.
    const ledgerDown = makeHandler({ markOk: false })
    const res = await ledgerDown.handler(await signedRequest(signup))
    expect(res.status).toBe(200)
    expect(await res.json()).toEqual({ skipped: 0, ledgerWrite: 'failed' })
    expect(ledgerDown.sent).toHaveLength(1)
    expect(ledgerDown.logs).toContain('ledger_write_failed')
  })

  it('sends but does not write the ledger when it is not available yet', async () => {
    const noLedger = makeHandler({ claim: 'unavailable' })
    const res = await noLedger.handler(await signedRequest(signup))
    expect(res.status).toBe(200)
    expect(noLedger.sent).toHaveLength(1)
    expect(noLedger.marks).toHaveLength(0)
  })

  it('rejects a non-POST method', async () => {
    const res = await ctx.handler(await signedRequest(signup, { method: 'GET' }))
    expect(res.status).toBe(405)
  })

  it('never puts an address in the response body', async () => {
    const res = await ctx.handler(await signedRequest(signup))
    expect(await res.text()).not.toContain('new@example.com')
  })
})
