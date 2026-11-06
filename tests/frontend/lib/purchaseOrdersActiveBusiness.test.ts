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
    // Draft saves now go through the transaction-backed RPC (which receives
    // p_business_id and re-derives membership server-side); status mutations
    // remain client updates and must be scoped by BOTH id and business_id.
    expect(source).toContain("supabase.rpc('save_draft_purchase_order'")
    expect(source).toContain('p_business_id: businessId')
    expect(source).toContain(".update({ status: newStatus }).eq('id', po.id).eq('business_id', businessId)")
    expect(source).toContain('activeBusinessRef.current !== businessId')
  })
})
