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
  })

  it('the export client names the business it is exporting', () => {
    const src = read('src/pages/DataExport.tsx')
    expect(src).toMatch(/businessId:\s*staff\.business_id/)
  })
})
