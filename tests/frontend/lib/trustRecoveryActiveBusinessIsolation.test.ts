import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/TrustRecovery.tsx', 'utf8')
const page = source.slice(source.indexOf('export default function TrustRecovery'), source.indexOf('function Section'))

describe('Trust & Recovery active-business isolation', () => {
  it('uses the selected business workspace', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(page).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
  })

  it('scopes trust health and audit logs to the captured business', () => {
    expect(page).toContain("supabase.rpc('trust_health', { p_business_id: businessId })")
    expect(page).toContain(".eq('business_id', businessId)")
  })

  it('clears data without a workspace and rejects stale async results', () => {
    expect(page).toContain('setHealth(null); setAuditEntries([]); setLoading(false); return')
    expect(page).toContain('activeBusinessRef.current !== businessId')
  })
})
