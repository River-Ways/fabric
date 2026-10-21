import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

describe('CRM mutation scope', () => {
  const source = readFileSync('src/pages/CRM.tsx', 'utf8')
  it('scopes deal update and delete by business', () => {
    expect(source).toContain(".eq('id', deal.id).eq('business_id', bid)")
    expect(source).toContain(".delete().eq('id', id).eq('business_id', bid)")
  })
  it('ignores mutation responses after a workspace switch', () => {
    expect(source).toContain('currentWorkspaceRef.current = bid')
    expect(source.match(/if \(mutationWorkspace !== currentWorkspaceRef\.current\) return/g)?.length).toBe(4)
  })
  it('clears tenant state and invalidates loads when switching workspaces', () => {
    expect(source).toContain('setEditingDeal(null)')
    expect(source).toContain('setShowAddDeal(false)')
    expect(source).toContain('setShowAddContact(false)')
    expect(source).toContain('return () => { loadRequestId.current += 1 }')
  })
  it('does not report success when RLS or concurrent deletion affects zero rows', () => {
    expect(source).toContain(".eq('id', deal.id).eq('business_id', bid).select('id')")
    expect(source).toContain(".eq('id', id).eq('business_id', bid).select('id')")
    expect(source).toContain("Deal update did not affect a permitted record")
    expect(source).toContain("Deal deletion did not affect a permitted record")
  })
  it('checks permissions before mutation', () => {
    expect(source).toContain('if (!canCreateDeal || !bid) return')
    expect(source).toContain('if (!canDeleteDeal || !bid || !deals.some(')
    expect(source).toContain('if (!canCreateContact || !bid) return')
  })
})
