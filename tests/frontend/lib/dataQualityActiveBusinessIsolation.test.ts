import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/DataQuality.tsx', 'utf8')
const page = source.slice(source.indexOf('export default function DataQuality'), source.indexOf('function FindingRow'))

describe('Data Quality active-business isolation', () => {
  it('uses the selected business workspace', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(page).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
  })

  it('clears prior findings and ignores stale data loads', () => {
    expect(page).toContain('setFindings([]); setLoading(false); return')
    expect(page).toContain('activeBusinessRef.current !== businessId')
  })

  it('runs scans for the captured business and rejects stale completions', () => {
    expect(page).toContain('const result = await scanDataQuality(businessId)')
    expect(page).toContain('if (activeBusinessRef.current !== businessId) return')
  })

  it('scopes finding resolution to the active business', () => {
    expect(page).toContain(".eq('id', id)\n      .eq('business_id', businessId)")
  })
})
