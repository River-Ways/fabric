import { describe, it, expect } from 'vitest'
import { readFileSync, readdirSync, existsSync } from 'node:fs'
import { resolve } from 'node:path'

// Request-control contract.
//
// The abuse-sensitive edge functions must consult a limiter before doing their
// expensive work. This is a source-level guard, not a behavioural one: it exists
// because a future edit could remove a guard and every other gate would stay
// green (the functions still typecheck and still return 200 for a single call).
// The behavioural proof lives in tests/database/45_rate_limiter_semantics.sql and
// the live bounded-burst check recorded in the reliability report.
//
// The limiter itself is Postgres-backed (public.check_edge_rate_limit), so the
// limit holds across Worker instances. A new in-memory limiter would NOT satisfy
// this contract, which is why the guard asserts the RPC is used.

const ROOT = resolve(__dirname, '../../..')
const FUNCTIONS = resolve(ROOT, 'supabase/functions')

// Expensive endpoints: each does external provider work, reads a large amount of
// data, or both. Keyed by directory name.
const LIMITED_FUNCTIONS: Array<{ dir: string; action: string; reason: string }> = [
  {
    dir: 'export-business-data',
    action: 'business_export',
    reason: 'reads every business table and streams a large artifact',
  },
  {
    dir: 'campaign-send',
    action: 'campaign_send',
    reason: 'fans out to every contact through the email provider',
  },
  {
    dir: 'discovery-source-ingest',
    action: 'discovery_source_ingest',
    reason: 'issues paid third-party search calls',
  },
  {
    dir: 'dispatch-webhooks',
    action: 'webhook_dispatch',
    reason: 'outbound egress to customer-configured endpoints',
  },
]

function source(dir: string): string {
  return readFileSync(resolve(FUNCTIONS, dir, 'index.ts'), 'utf8')
}

describe('edge function request control', () => {
  it.each(LIMITED_FUNCTIONS)(
    '$dir consults the Postgres limiter ($reason)',
    ({ dir, action }) => {
      const src = source(dir)
      expect(src).toContain('check_edge_rate_limit')
      expect(src).toContain(action)
    },
  )

  it.each(LIMITED_FUNCTIONS)('$dir returns 429 when the limiter denies', ({ dir }) => {
    const src = source(dir)
    expect(src).toContain('429')
    // A denied request must be distinguishable from a successful one.
    expect(/rate limit exceeded|rate_limited/i.test(src)).toBe(true)
  })

  it.each(LIMITED_FUNCTIONS)('$dir fails closed when the limiter is unavailable', ({ dir }) => {
    const src = source(dir)
    // Every guarded function must handle the error branch explicitly rather than
    // letting an undefined result fall through as "allowed".
    expect(/limit(Error|Unavailable)|rate limit unavailable/i.test(src)).toBe(true)
  })

  it('no guarded function trusts a client-supplied identifier for the limit key', () => {
    for (const { dir } of LIMITED_FUNCTIONS) {
      const src = source(dir)
      // The key must be a server-derived value (business id resolved from the
      // caller's own memberships), never a body/query parameter.
      expect(src).not.toMatch(/check_edge_rate_limit[\s\S]{0,200}p_identifier:\s*body\./)
      expect(src).not.toMatch(/check_edge_rate_limit[\s\S]{0,200}p_identifier:\s*req\./)
    }
  })

  it('the in-memory helper is not used as a security boundary', () => {
    // _shared/security.ts exports checkRateLimit backed by a module-scoped Map.
    // That state is per-isolate, so it cannot bound a distributed limit; it is
    // acceptable for best-effort UX throttling only. No edge function may rely on
    // it for the endpoints above.
    const dirs = readdirSync(FUNCTIONS, { withFileTypes: true })
      .filter((e) => e.isDirectory() && e.name !== '_shared')
      .map((e) => e.name)
    const offenders: string[] = []
    for (const dir of dirs) {
      const path = resolve(FUNCTIONS, dir, 'index.ts')
      if (!existsSync(path)) continue
      const src = readFileSync(path, 'utf8')
      if (/\bcheckRateLimit\s*\(/.test(src)) offenders.push(dir)
    }
    expect(offenders).toEqual([])
  })
})

// Trusted client-IP contract.
//
// A forwarding header is attacker-controlled unless a trusted proxy strips it
// and substitutes its own observation. Measured against the live project,
// Cloudflare strips exactly one of these from a client — `cf-connecting-ip` —
// while `x-forwarded-for`, `x-real-ip`, `true-client-ip` and `cf-ray` all pass
// through unchanged. So `cf-connecting-ip` is the only header that carries a
// verified client address, and every other one is an attacker-chosen string.
//
// This guard exists because the previous code read `x-forwarded-for` and wrote
// it into the payment ledger as `payer_ip`, i.e. it recorded a value the caller
// could set to anything. Nothing failed, because the field is write-only and no
// consumer existed to notice. A source guard is the only thing that catches a
// reintroduction before it reaches a security decision.
describe('trusted client IP', () => {
  const SHARED = resolve(FUNCTIONS, '_shared/clientIp.ts')

  function functionSources(): Array<{ dir: string; src: string }> {
    return readdirSync(FUNCTIONS, { withFileTypes: true })
      .filter((e) => e.isDirectory() && e.name !== '_shared')
      .map((e) => e.name)
      .filter((dir) => existsSync(resolve(FUNCTIONS, dir, 'index.ts')))
      .map((dir) => ({ dir, src: readFileSync(resolve(FUNCTIONS, dir, 'index.ts'), 'utf8') }))
  }

  it('the shared resolver exists and trusts only cf-connecting-ip', () => {
    expect(existsSync(SHARED)).toBe(true)
    const src = readFileSync(SHARED, 'utf8')
    expect(src).toContain("headers.get('cf-connecting-ip')")
    // It must never fall back to a client-settable header.
    for (const header of ['x-forwarded-for', 'x-real-ip', 'true-client-ip']) {
      expect(src).not.toContain(`headers.get('${header}')`)
    }
  })

  it('no edge function treats x-forwarded-for as the client address', () => {
    const offenders: string[] = []
    for (const { dir, src } of functionSources()) {
      // Reading it is the defect; a comment mentioning it is not.
      if (/headers\.get\(\s*['"]x-forwarded-for['"]\s*\)/.test(src)) offenders.push(dir)
      if (/req\.headers\.get\(\s*['"]x-forwarded-for['"]\s*\)/.test(src)) offenders.push(dir)
    }
    expect(offenders).toEqual([])
  })

  it('no edge function treats x-real-ip or true-client-ip as the client address', () => {
    const offenders: string[] = []
    for (const { dir, src } of functionSources()) {
      if (/headers\.get\(\s*['"](x-real-ip|true-client-ip)['"]\s*\)/.test(src)) offenders.push(dir)
    }
    expect(offenders).toEqual([])
  })

  it('IP-keyed functions derive the address through the shared resolver', () => {
    // auth-guard fingerprints the client IP to key the pre-auth limiter, so it
    // must not roll its own header parsing.
    const src = readFileSync(resolve(FUNCTIONS, 'auth-guard/index.ts'), 'utf8')
    expect(src).toContain('verifiedClientFingerprint')
    expect(src).toContain("from \"../_shared/clientIp.ts\"")
    // The fingerprint namespace must be preserved so existing counters survive.
    expect(src).toContain('avenize:auth-guard-v1:')
  })

  it('the checkout records only a proxy-verified address as payer_ip', () => {
    const src = readFileSync(resolve(FUNCTIONS, 'subscription-management/index.ts'), 'utf8')
    expect(src).toContain('resolveClientIp(req.headers).ip')
    expect(src).not.toMatch(/payer_ip\s*:\s*String\(/)
    expect(src).not.toMatch(/payer_ip[\s\S]{0,80}x-forwarded-for/)
  })
})
