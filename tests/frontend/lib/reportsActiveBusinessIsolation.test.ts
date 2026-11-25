import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/Reports.tsx', 'utf8')

describe('Reports active-business isolation', () => {
  it('uses the selected workspace instead of only the staff default', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(source).toContain('const bid=activeBusinessId??staff?.business_id??null')
  })

  it('scopes every report query to the selected business', () => {
    expect((source.match(/\.eq\('business_id',businessId\)/g) || []).length).toBe(6)
  })

  it('clears old metrics while loading and ignores stale workspace responses', () => {
    expect(source).toContain('setStats({dealsWon:0,revenueClosed:0,invoicesPaid:0,paymentsReceived:0,invoicesOutstanding:0,totalTasks:0,completedTasks:0});const start=')
    expect(source).toContain('if(activeBusinessRef.current!==businessId)return')
  })

  it('uses the active business as the data-loading dependency', () => {
    expect(source).toContain('},[bid,from,to])')
    expect(source).not.toContain('const bid=staff.business_id')
  })
})
