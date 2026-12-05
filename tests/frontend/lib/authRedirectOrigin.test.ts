import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { resolveAuthRedirectOrigin, preserveAuthRedirectQuery } from '../../../src/lib/productionDomain'

// P0 incident: "PKCE code verifier not found in storage" on Google sign-in at
// app.avenize.com.
//
// Mechanism: supabase-js (flowType 'pkce') persists the code verifier in the
// localStorage of the origin that STARTS the sign-in. The app forced
// `redirectTo` to the *marketing* host (https://avenize.com) while the user
// signed in on app.avenize.com, so the OAuth round-trip returned to a different
// origin than the one holding the verifier. The callback then either could not
// read the verifier (different origin) or was cross-host redirected by the
// Cloudflare worker with the `?code=` stripped. Sign-in could not complete.
//
// These assertions pin the contract: an auth redirect must return to the SAME
// origin that started the flow, so the PKCE verifier is readable.

const read = (p: string) => readFileSync(resolve(process.cwd(), p), 'utf8')

describe('auth redirect origin — PKCE verifier continuity', () => {
  it('returns to the origin that started the flow (same-origin round trip)', () => {
    // app.avenize.com starts -> app.avenize.com receives the callback.
    expect(resolveAuthRedirectOrigin('https://app.avenize.com', 'https://avenize.com', true))
      .toBe('https://app.avenize.com')
    // the apex host, if a user started there, stays there
    expect(resolveAuthRedirectOrigin('https://avenize.com', 'https://avenize.com', true))
      .toBe('https://avenize.com')
    // local dev
    expect(resolveAuthRedirectOrigin('http://localhost:5173', 'https://avenize.com', false))
      .toBe('http://localhost:5173')
  })

  it('never moves a sign-in from the app host to the marketing host', () => {
    const origin = resolveAuthRedirectOrigin('https://app.avenize.com', 'https://avenize.com', true)
    expect(origin).not.toBe('https://avenize.com')
  })

  it('falls back to the configured site URL, then app.avenize.com', () => {
    // no runtime origin (SSR/build): use the configured site URL
    expect(resolveAuthRedirectOrigin('', 'https://app.avenize.com', true))
      .toBe('https://app.avenize.com')
    // nothing configured at all in prod: the app host, never the marketing host
    expect(resolveAuthRedirectOrigin('', '', true)).toBe('https://app.avenize.com')
    // nothing configured in dev: localhost
    expect(resolveAuthRedirectOrigin('', '', false)).toBe('http://localhost:5173')
  })

  it('normalizes a trailing slash and ignores a configured path', () => {
    expect(resolveAuthRedirectOrigin('https://app.avenize.com/', '', true))
      .toBe('https://app.avenize.com')
    expect(resolveAuthRedirectOrigin('', 'https://app.avenize.com/', true))
      .toBe('https://app.avenize.com')
  })
})

describe('auth redirect query preservation — invitation continuity', () => {
  const canonical = 'https://app.avenize.com/auth/callback'

  it('preserves a same-origin invitation token', () => {
    expect(preserveAuthRedirectQuery(
      canonical,
      'https://app.avenize.com/auth/callback?token=abc123',
      'https://app.avenize.com',
    )).toBe(`${canonical}?token=abc123`)
  })

  it('preserves same-origin recovery and flow parameters', () => {
    expect(preserveAuthRedirectQuery(
      canonical,
      '/auth/callback?type=recovery&token=abc123',
      'https://app.avenize.com',
    )).toBe(`${canonical}?type=recovery&token=abc123`)
  })

  it('rejects a cross-origin callback query', () => {
    expect(preserveAuthRedirectQuery(
      canonical,
      'https://attacker.example/auth/callback?token=secret',
      'https://app.avenize.com',
    )).toBe(canonical)
  })

  it('rejects a non-callback path even on the same origin', () => {
    expect(preserveAuthRedirectQuery(
      canonical,
      'https://app.avenize.com/other?token=secret',
      'https://app.avenize.com',
    )).toBe(canonical)
  })
})

describe('source guards — no second origin is introduced', () => {
  const domainSrc = read('src/lib/productionDomain.ts')
  const supabaseSrc = read('src/lib/supabase.ts')

  it('does not hardcode the marketing host as a production constant', () => {
    // The previous defect: `const CANONICAL_PRODUCTION_ORIGIN = 'https://avenize.com'`
    // returned in PROD, moving the callback off the origin that holds the verifier.
    expect(domainSrc).not.toMatch(/['"]https:\/\/avenize\.com['"]/)
  })

  it('derives the redirect from the runtime origin', () => {
    expect(domainSrc).toMatch(/window\.location\.origin/)
  })

  it('preserves caller-supplied safe query strings through auth wrappers', () => {
    expect(supabaseSrc).toContain('getAvenizeAuthRedirect(credentials.options?.redirectTo)')
    expect(supabaseSrc).toContain('getAvenizeAuthRedirect(credentials.options?.emailRedirectTo)')
    expect(supabaseSrc).toContain('getAvenizeAuthRedirect(emailCredentials.options?.emailRedirectTo)')
  })
})

describe('Cloudflare worker — callback parameters survive cross-host redirects', () => {
  const workerSrc = read('cloudflare/worker.ts')

  it('carries the query string through cross-host redirects', () => {
    // A callback code must never be stripped when the worker moves a request
    // between hosts (avenize.com app paths -> app.avenize.com).
    expect(workerSrc).toMatch(/target\.search\s*=\s*url\.search/)
  })
})
