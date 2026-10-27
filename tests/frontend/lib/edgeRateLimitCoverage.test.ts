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
