import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

/**
 * Source-level regression guard for organization membership lookup.
 * This is deliberately not a substitute for authenticated browser tests.
 */
describe('Global Structure membership verification guard', () => {
  const source = readFileSync(resolve('src/components/GlobalStructureSection.tsx'), 'utf8')
  const loadBody = source.split('  async function load() {')[1]?.split('  useEffect(() => { load() }')[0] ?? ''

  it('clears any previous management role before rechecking access', () => {
    expect(loadBody).toMatch(/setLoading\(true\)[\s\S]*?setMembershipRole\(null\)/)
  })

  it('captures membership query errors rather than discarding them', () => {
    expect(loadBody).toMatch(/data: membership, error: membershipError/)
    expect(loadBody).toMatch(/if \(membershipError \|\| !membership\)/)
  })

  it('fails closed and ends loading when membership cannot be verified', () => {
    expect(loadBody).toMatch(/if \(membershipError \|\| !membership\) \{[\s\S]*?setMembershipRole\(null\)[\s\S]*?setError\([\s\S]*?setLoading\(false\)[\s\S]*?return/)
  })

  it('does not continue to organization data loading when signed out', () => {
    expect(loadBody).toMatch(/else \{\s*setMembershipRole\(null\)\s*setError\('Please sign in[\s\S]*?setLoading\(false\)\s*return/)
  })
})
