import { webcrypto } from 'node:crypto'
import { beforeAll, describe, expect, it } from 'vitest'
import {
  buildVerifyUrl,
  computeSignature,
  escapeHtml,
  parseHookSecret,
  renderHookEmails,
  subjectForAction,
  verifyWebhookSignature,
} from '../../../supabase/functions/_shared/authEmailHook'

// jsdom's crypto has no subtle; the module uses the WebCrypto global at call time.
beforeAll(() => {
  if (!globalThis.crypto?.subtle) {
    Object.defineProperty(globalThis, 'crypto', { value: webcrypto, configurable: true })
  }
})

const SECRET_BASE64 = btoa('avenize-test-hook-secret')
const secret = parseHookSecret(`v1,whsec_${SECRET_BASE64}`)!

describe('parseHookSecret', () => {
  it('accepts the format Supabase displays', () => {
    expect(parseHookSecret(`v1,whsec_${SECRET_BASE64}`)).not.toBeNull()
  })

  it('accepts a bare base64 secret', () => {
    expect(parseHookSecret(SECRET_BASE64)).not.toBeNull()
  })

  it('rejects missing or unusable values', () => {
    expect(parseHookSecret(undefined)).toBeNull()
    expect(parseHookSecret('')).toBeNull()
    expect(parseHookSecret('v1,whsec_')).toBeNull()
    expect(parseHookSecret('not base64!!')).toBeNull()
  })
})

describe('verifyWebhookSignature', () => {
  const body = JSON.stringify({ user: { email: 'a@example.com' }, email_data: { token_hash: 'abc', email_action_type: 'signup' } })
  const id = 'msg_1'
  const now = 1_800_000_000

  async function sign(timestamp: string, payload = body) {
    return computeSignature(secret, `${id}.${timestamp}.${payload}`)
  }

  it('accepts a fresh, correctly signed request', async () => {
    const timestamp = String(now)
    const verdict = await verifyWebhookSignature({
      secret,
      id,
      timestamp,
      signatureHeader: `v1,${await sign(timestamp)}`,
      body,
      nowSeconds: now,
    })
    expect(verdict).toBe('ok')
  })

  it('accepts a header carrying several signatures', async () => {
    const timestamp = String(now)
    const verdict = await verifyWebhookSignature({
      secret,
      id,
      timestamp,
      signatureHeader: `v1,AAAA v1,${await sign(timestamp)}`,
      body,
      nowSeconds: now,
    })
    expect(verdict).toBe('ok')
  })

  it('rejects a tampered body', async () => {
    const timestamp = String(now)
    const verdict = await verifyWebhookSignature({
      secret,
      id,
      timestamp,
      signatureHeader: `v1,${await sign(timestamp)}`,
      body: body.replace('a@example.com', 'attacker@example.com'),
      nowSeconds: now,
    })
    expect(verdict).toBe('bad_signature')
  })

  it('rejects a signature made with a different secret', async () => {
    const timestamp = String(now)
    const other = parseHookSecret(btoa('a-different-secret'))!
    const verdict = await verifyWebhookSignature({
      secret,
      id,
      timestamp,
      signatureHeader: `v1,${await computeSignature(other, `${id}.${timestamp}.${body}`)}`,
      body,
      nowSeconds: now,
    })
    expect(verdict).toBe('bad_signature')
  })

  it('rejects a stale timestamp (replay)', async () => {
    const timestamp = String(now - 3600)
    const verdict = await verifyWebhookSignature({
      secret,
      id,
      timestamp,
      signatureHeader: `v1,${await sign(timestamp)}`,
      body,
      nowSeconds: now,
    })
    expect(verdict).toBe('stale_timestamp')
  })

  it('reports missing headers distinctly', async () => {
    const verdict = await verifyWebhookSignature({ secret, id: null, timestamp: null, signatureHeader: null, body, nowSeconds: now })
    expect(verdict).toBe('missing_headers')
  })
})

const PROJECT = 'https://kgsgqvatyleetyquffya.supabase.co'
const APP = 'https://app.avenize.com'

describe('buildVerifyUrl', () => {
  it('targets the PROJECT auth endpoint, not the application host', () => {
    const url = buildVerifyUrl(PROJECT, {
      site_url: APP,
      token_hash: 'abc123',
      email_action_type: 'signup',
      redirect_to: `${APP}/app?x=1&y=2`,
    })
    expect(url.startsWith(`${PROJECT}/auth/v1/verify?token=abc123&type=signup`)).toBe(true)
    // The application host may only appear as the redirect target.
    expect(url).not.toContain(`${APP}/auth/v1/verify`)
    expect(url).toContain(`redirect_to=${encodeURIComponent(`${APP}/app?x=1&y=2`)}`)
  })

  it('falls back to site_url as the redirect when redirect_to is absent', () => {
    const url = buildVerifyUrl(PROJECT, { site_url: APP, token_hash: 't', email_action_type: 'recovery' })
    expect(url.startsWith(`${PROJECT}/auth/v1/verify`)).toBe(true)
    expect(url).toContain(`redirect_to=${encodeURIComponent(APP)}`)
  })

  it('accepts an explicit token hash, so a second address gets its own link', () => {
    const url = buildVerifyUrl(PROJECT, { site_url: APP, token_hash: 'first', email_action_type: 'email_change' }, 'second')
    expect(url).toContain('token=second')
    expect(url).not.toContain('token=first')
  })

  it('tolerates a trailing slash on the project url', () => {
    const url = buildVerifyUrl(`${PROJECT}/`, { token_hash: 't', email_action_type: 'signup' })
    expect(url.startsWith(`${PROJECT}/auth/v1/verify`)).toBe(true)
    expect(url).not.toContain('//auth/v1')
  })
})

describe('subjectForAction', () => {
  it('names each supported action', () => {
    expect(subjectForAction('signup')).toMatch(/confirm/i)
    expect(subjectForAction('recovery')).toMatch(/reset/i)
    expect(subjectForAction('invite')).toMatch(/invited/i)
    expect(subjectForAction('magiclink')).toMatch(/sign-in link/i)
    expect(subjectForAction('email_change_new')).toMatch(/new email/i)
  })

  it('falls back for unknown actions rather than throwing', () => {
    expect(subjectForAction('something_new')).toBe('Avenize account verification')
    expect(subjectForAction(undefined)).toBe('Avenize account verification')
  })
})

describe('renderHookEmails', () => {
  it('sends one message to the account address for signup', () => {
    const messages = renderHookEmails(
      {
        user: { email: 'new@example.com' },
        email_data: { token_hash: 'h', email_action_type: 'signup', site_url: APP },
      },
      PROJECT,
    )
    expect(messages).toHaveLength(1)
    expect(messages[0].to).toBe('new@example.com')
    expect(messages[0].verifyUrl.startsWith(`${PROJECT}/auth/v1/verify?token=h`)).toBe(true)
    expect(messages[0].html).toContain(`${PROJECT}/auth/v1/verify`)
  })

  it('sends TWO messages for a secure email change, one per address', () => {
    const messages = renderHookEmails(
      {
        user: { email: 'old@example.com', new_email: 'new@example.com' },
        email_data: {
          token_hash: 'current-hash',
          token_hash_new: 'pending-hash',
          email_action_type: 'email_change',
          site_url: APP,
        },
      },
      PROJECT,
    )
    expect(messages).toHaveLength(2)
    expect(messages.map((m) => m.to).sort()).toEqual(['new@example.com', 'old@example.com'])
    const toCurrent = messages.find((m) => m.to === 'old@example.com')!
    const toPending = messages.find((m) => m.to === 'new@example.com')!
    expect(toCurrent.verifyUrl).toContain('token=current-hash')
    expect(toPending.verifyUrl).toContain('token=pending-hash')
    // Both links must still point at the Auth API, never at the app host.
    for (const message of messages) expect(message.verifyUrl.startsWith(PROJECT)).toBe(true)
  })

  it('sends only the pending-address message when there is no current token', () => {
    const messages = renderHookEmails(
      {
        user: { email: 'old@example.com', new_email: 'new@example.com' },
        email_data: { token_hash_new: 'pending-hash', email_action_type: 'email_change', site_url: APP },
      },
      PROJECT,
    )
    expect(messages).toHaveLength(1)
    expect(messages[0].to).toBe('new@example.com')
  })

  it('addresses the pending address for email_change_new', () => {
    const messages = renderHookEmails(
      {
        user: { email: 'old@example.com', new_email: 'new@example.com' },
        email_data: { token_hash: 'h', email_action_type: 'email_change_new', site_url: APP },
      },
      PROJECT,
    )
    expect(messages[0].to).toBe('new@example.com')
  })

  it('returns nothing when there is no recipient, so the caller fails loudly', () => {
    expect(renderHookEmails({ email_data: { token_hash: 'h' } }, PROJECT)).toHaveLength(0)
  })

  it('cannot be broken out of the href by the token value', () => {
    const messages = renderHookEmails(
      {
        user: { email: 'x@example.com' },
        email_data: { token_hash: '"><script>', email_action_type: 'signup', site_url: APP },
      },
      PROJECT,
    )
    expect(messages[0].html).not.toContain('<script>')
    expect(messages[0].html).not.toContain('token=">')
    expect(messages[0].html).toContain('token=%22%3E%3Cscript%3E')
  })
})

describe('escapeHtml', () => {
  it('neutralises the characters that matter in an attribute', () => {
    expect(escapeHtml(`<>&"'`)).toBe('&lt;&gt;&amp;&quot;&#39;')
  })
})
