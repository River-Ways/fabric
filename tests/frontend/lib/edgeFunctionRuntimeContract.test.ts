import { describe, it, expect } from 'vitest'
import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (p: string) => readFileSync(resolve(p), 'utf8')

/**
 * The edge-function runtime contract.
 *
 * A Supabase edge function that resolves the caller's identity must use a
 * client carrying the caller's JWT. `auth.uid()` is NULL on a service-role
 * client, so calling a JWT-dependent helper (`get_current_staff`,
 * `can_export_business_data`, …) through one resolves to nothing — which denies
 * every caller, including a legitimate owner.
 *
 * `export-business-data` had exactly that shape: one service-role client, used
 * for both `auth.getUser()` and the membership/authority RPCs. Export answered
 * "Business membership required" (403) for everyone. Locked here so a
 * regression fails the unit suite rather than production.
 */
describe('edge function runtime contract', () => {
  const FUNCTIONS = resolve('supabase/functions')

  const functionFiles = readdirSync(FUNCTIONS, { withFileTypes: true })
    .filter((e) => e.isDirectory() && !e.name.startsWith('_'))
    .map((e) => ({ name: e.name, path: `${FUNCTIONS}/${e.name}/index.ts` }))
    .filter((e) => {
      try { readFileSync(e.path); return true } catch { return false }
    })

  // RPCs that resolve their caller through auth.uid(). Calling any of these on a
  // service-role client silently yields zero rows instead of an error.
  const JWT_DEPENDENT = [
    'get_current_staff',
    'get_current_membership',
    'can_export_business_data',
    'can_export_scoped_data',
    'export_authority_for_user',
    'can_access_module',
  ]

  it('finds the edge functions to inspect', () => {
    expect(functionFiles.length).toBeGreaterThan(5)
  })

  it('never calls a JWT-dependent RPC on the service-role client', () => {
    const offenders: string[] = []
    for (const fn of functionFiles) {
      const src = read(fn.path.replace(resolve('.'), '.'))
      for (const rpc of JWT_DEPENDENT) {
        // `admin.rpc('x')` / `service.rpc("x")` — the service-role handles used
        // in this repo for the RLS-bypassing client.
        const bad = new RegExp(`\\b(?:admin|service|serviceClient|adminClient)\\.rpc\\(\\s*["']${rpc}["']`)
        if (bad.test(src)) offenders.push(`${fn.name} -> ${rpc}`)
      }
    }
    expect(offenders).toEqual([])
  })

  it('export-business-data resolves the caller with their own jwt', () => {
    const src = read('supabase/functions/export-business-data/index.ts')

    // A user-scoped client carrying the caller's token must be created …
    expect(src).toMatch(/global:\s*\{\s*headers:\s*\{\s*Authorization/)
    expect(src).toMatch(/Bearer \$\{token\}/)

    // … and the identity/authority RPCs must run on it, not on the admin client.
    expect(src).toMatch(/userClient\s*\n?\s*\.rpc\("get_current_staff"\)/)
    expect(src).toMatch(/userClient\s*\n?\s*\.rpc\("can_export_business_data"/)
    expect(src).not.toMatch(/admin\s*\n?\s*\.rpc\("get_current_staff"\)/)
    expect(src).not.toMatch(/admin\s*\n?\s*\.rpc\("can_export_business_data"/)
  })

  it('export-business-data scopes the export to a named, verified business', () => {
    const src = read('supabase/functions/export-business-data/index.ts')

    // The requested business must come from the request body …
    expect(src).toContain('businessId')
    // … and be checked against the caller's own memberships.
    expect(src).toMatch(/memberBusinessIds\.includes\(businessId\)/)
    expect(src).toContain('not_a_member_of_business')
    expect(src).toContain('business_selection_required')
    expect(src).toMatch(/row\.active !== false && row\.is_active !== false/)
    expect(src).not.toMatch(/memberBusinessIds\[0\]\s*\?\?\s*staff\.business_id/)
  })

  it('the export client names the business it is exporting', () => {
    const src = read('src/pages/DataExport.tsx')
    expect(src).toContain('const businessId = activeBusinessId')
    expect(src).toMatch(/businessId:\s*businessId/)
    expect(src).toMatch(/getUserExports\(businessId, 50\)/)
  })
})

/**
 * Browser-reachability contract for edge functions.
 *
 * A function invoked from the browser (`supabase.functions.invoke`) is a
 * cross-origin request: the browser sends an OPTIONS preflight first and blocks
 * the call unless it answers 2xx WITH `Access-Control-Allow-Origin`. A missing
 * OPTIONS handler answers 405, and the failure surfaces to the user as an opaque
 * network error.
 *
 * `export-business-data` was called from `DataExport.tsx` but had no CORS at
 * all — the export journey was unreachable in production even though the
 * function was deployed (and the production verifier reported it DEPLOYED,
 * because it only checked for a non-404). Locked here so a regression fails the
 * unit suite rather than production.
 */
describe('browser-invoked edge functions handle CORS preflight', () => {
  const FILES = (() => {
    const out: string[] = []
    const walk = (dir: string) => {
      for (const e of readdirSync(dir, { withFileTypes: true })) {
        const full = `${dir}/${e.name}`
        if (e.isDirectory()) walk(full)
        else if (/\.tsx?$/.test(e.name)) out.push(full)
      }
    }
    walk(resolve('src'))
    return out
  })()

  // Every edge function the app invokes from the browser.
  const invoked = new Set<string>()
  for (const f of FILES) {
    const src = read(f)
    for (const m of src.matchAll(/functions\.invoke\(\s*['"]([a-z0-9-]+)['"]/g)) invoked.add(m[1])
    for (const m of src.matchAll(/\/functions\/v1\/([a-z0-9-]+)/g)) invoked.add(m[1])
  }

  it('every browser-invoked function defines an OPTIONS handler and CORS headers', () => {
    expect(invoked.size).toBeGreaterThan(0)
    const offenders: string[] = []
    for (const fn of invoked) {
      const entry = `supabase/functions/${fn}/index.ts`
      let src: string
      try { src = read(entry) } catch { offenders.push(`${fn} (no definition)`); continue }
      const hasOptions = /method\s*===?\s*['"]OPTIONS['"]/.test(src)

      // CORS may come from a shared helper rather than the function file, so
      // follow its relative imports before concluding the header is missing.
      // Flagging correct code is the failure mode this check must avoid.
      const sources = [src]
      for (const m of src.matchAll(/from\s+['"](\.[^'"]+\.ts)['"]/g)) {
        const rel = m[1].replace(/^\.\.?\//, '')
        const prefix = m[1].startsWith('../') ? 'supabase/functions/' : `supabase/functions/${fn}/`
        for (const cand of [`${prefix}${rel}`, `supabase/functions/${rel}`]) {
          try { sources.push(read(cand)); break } catch { /* not this candidate */ }
        }
      }
      const hasOrigin = sources.some((x) => /Access-Control-Allow-Origin/.test(x))
      if (!hasOptions || !hasOrigin) offenders.push(`${fn} (options=${hasOptions}, cors=${hasOrigin})`)
    }
    expect(offenders, `browser-invoked functions missing CORS preflight: ${offenders.join(', ')}`).toEqual([])
  })

  it('the production verifier checks the CORS preflight, not just reachability', () => {
    const src = read('scripts/verify_production_contract.py')
    expect(src).toMatch(/def browser_preflight_ok/)
    expect(src).toContain('Access-Control-Allow-Origin')
    // The verdict must fail when a browser-referenced function cannot preflight.
    expect(src).toMatch(/preflight_failed/)
    expect(src).toMatch(/edge_functions_preflight_failed/)
  })
})
