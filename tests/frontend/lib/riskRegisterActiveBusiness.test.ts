import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/RiskRegister.tsx', 'utf8')
const page = source.slice(source.indexOf('export default function RiskRegister'), source.indexOf('function RiskRow'))
const modal = source.slice(source.indexOf('function RiskModal'), source.length)

describe('Risk Register active-business isolation', () => {
  it('uses the selected business workspace', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(page).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
  })

  it('scopes risk and staff reads to the selected business', () => {
    expect(page).toContain(".from('business_risks').select('*').eq('business_id', businessId)")
    expect(page).toContain(".from('staff').select('id, full_name').eq('business_id', businessId)")
  })

  it('does not retain old workspace data or accept stale reads', () => {
    expect(page).toContain('setRisks([]); setStaffList([]); setLoading(false)')
    expect(page).toContain('activeBusinessRef.current !== businessId')
  })

  it('scopes delete, status update, and edit to the active business', () => {
    expect(page).toContain(".delete().eq('id', id).eq('business_id', businessId)")
    expect(page).toContain(".update({ status }).eq('id', r.id).eq('business_id', businessId)")
    expect(modal).toContain(".update(payload).eq('id', risk.id).eq('business_id', businessId)")
  })

  it('remounts the edit modal on workspace change', () => {
    expect(page).toContain('<RiskModal key={bid} businessId={bid}')
  })
})
