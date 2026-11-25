import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/PurchaseOrders.tsx', 'utf8')

describe('purchase orders active workspace scope', () => {
  it('uses the selected business for the purchase-order workspace', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(source).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
    expect(source).toContain(".eq('business_id', businessId).order('created_at'")
  })

  it('scopes order mutations by both order id and business id', () => {
    expect(source).toContain(".eq('id', editing.id)")
    expect(source).toContain(".eq('business_id', businessId)")
    expect(source).toContain('activeBusinessRef.current !== businessId')
  })
})
