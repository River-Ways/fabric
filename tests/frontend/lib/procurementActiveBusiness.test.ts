import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/Procurement.tsx', 'utf8')

describe('procurement active workspace scope', () => {
  it('uses the selected business for requests, RFQs, and vendors', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(source).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
    expect(source).toContain(".from('purchase_requests').select('*').eq('business_id', businessId)")
    expect(source).toContain(".from('rfqs').select('*').eq('business_id', businessId)")
    expect(source).toContain(".from('vendors').select('id, name').eq('business_id', businessId)")
  })

  it('rejects stale results when the selected workspace changes', () => {
    expect(source).toContain('activeBusinessRef.current !== businessId')
  })
})
