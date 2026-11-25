import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

describe('CRM mutation scope', () => {
  const source = readFileSync('src/pages/CRM.tsx', 'utf8')
  it('scopes deal update and delete by business', () => {
    expect(source).toContain(".eq('id', deal.id).eq('business_id', businessId)")
    expect(source).toContain(".delete().eq('id', id).eq('business_id', businessId)")
  })
  it('ignores mutation responses after a workspace switch', () => {
    expect(source).toContain('activeBusinessRef.current = bid')
    // Every mutation path must re-check the workspace after awaiting; the
    // count is the invariant, so assert it exactly.
    expect(source.match(/if \(activeBusinessRef\.current !== businessId\) return/g)?.length).toBe(8)
  })
  it('clears tenant state and invalidates loads when switching workspaces', () => {
    expect(source).toContain('setEditingDeal(null)')
    expect(source).toContain('setShowAddDeal(false)')
    expect(source).toContain('setShowAddContact(false)')
    expect(source).toContain('return () => { loadRequestId.current += 1 }')
  })
  it('does not report success when RLS or concurrent deletion affects zero rows', () => {
    // The zero-row check is now the authoritative maybeSingle() null test
    // (with an explicit user-facing message) rather than a thrown Error.
    expect(source).toContain(".eq('id', deal.id).eq('business_id', businessId).select('id').maybeSingle()")
    expect(source).toContain(".eq('id', id).eq('business_id', businessId).select('id').maybeSingle()")
    expect(source).toContain('This deal could not be updated. Check your access and try again.')
    expect(source).toContain('This deal could not be deleted. Check your access and try again.')
  })
  it('checks permissions before mutation', () => {
    expect(source).toContain('if (!canCreateDeal || !businessId) return')
    expect(source).toContain('if (!canDeleteDeal || !businessId || !deal || deal.business_id !== businessId) return')
    expect(source).toContain('if (!canCreateContact || !businessId) return')
  })
})
