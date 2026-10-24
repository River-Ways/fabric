import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/CRM.tsx', 'utf8')
const loadData = source.slice(source.indexOf('const loadData = async'), source.indexOf('const addDeal = async'))

describe('CRM active-business request identity', () => {
  it('captures one business ID for both parallel reads', () => {
    expect(loadData).toContain('const businessId = bid')
    expect(loadData).toContain(".eq('business_id', businessId)")
  })

  it('checks both request sequence and current business before accepting results or errors', () => {
    expect(loadData).toContain('requestId !== loadRequestId.current || activeBusinessRef.current !== businessId')
    expect(loadData).toContain('requestId === loadRequestId.current && activeBusinessRef.current === businessId')
  })

  it('does not leave a stale workspace request in control of loading state', () => {
    expect(loadData).toContain('if (requestId === loadRequestId.current && activeBusinessRef.current === businessId) setLoading(false)')
  })
})
