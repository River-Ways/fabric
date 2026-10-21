import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/SelfAudit.tsx', 'utf8')
const page = source.slice(source.indexOf('export default function SelfAudit'), source.indexOf('function FindingCard'))

describe('Self-Audit active-business isolation', () => {
  it('uses the selected business workspace', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(page).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
  })

  it('passes the captured workspace to the audit RPC and persisted findings query', () => {
    expect(page).toContain("supabase.rpc('run_system_health_audit', { p_business_id: businessId })")
    expect(page).toContain(".from('self_audit_findings')")
    expect(page).toContain(".eq('business_id', businessId)")
  })

  it('clears findings when no workspace is selected and ignores stale results', () => {
    expect(page).toContain('if (!businessId) { setFindings([]); setLoading(false); setLastRun(null); return }')
    expect(page).toContain('if (activeBusinessRef.current !== businessId) return')
  })

  it('creates remediation tickets for the captured business only', () => {
    expect(page).toContain('business_id: businessId')
    expect(page).toContain('if (!businessId || !f || activeBusinessRef.current !== businessId) return')
  })
})
