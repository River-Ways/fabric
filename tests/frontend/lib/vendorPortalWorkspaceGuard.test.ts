import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/VendorPortal.tsx', 'utf8')
const invite = source.slice(source.indexOf('  async function invite()'), source.indexOf('\n  if (loading)'))

describe('vendor portal invite workspace boundary', () => {
  it('uses the selected business workspace rather than only the staff default', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(source).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
  })

  it('captures the business context before asynchronous work', () => {
    expect(invite).toContain('const businessId = bid')
    expect(invite).toContain('if (!businessId || activeBusinessRef.current !== businessId) return')
  })

  it('rechecks the active workspace after contact lookup before creating the portal account', () => {
    const contactLookup = invite.indexOf(".from('contacts')")
    const workspaceGuard = invite.indexOf('if (activeBusinessRef.current !== businessId) return')
    const portalInsert = invite.indexOf(".from('portal_accounts').insert({")
    expect(contactLookup).toBeGreaterThanOrEqual(0)
    expect(workspaceGuard).toBeGreaterThan(contactLookup)
    expect(portalInsert).toBeGreaterThan(workspaceGuard)
    expect(invite).toContain('business_id: businessId')
    expect(invite).toContain("if (activeBusinessRef.current !== businessId) return")
  })
})
