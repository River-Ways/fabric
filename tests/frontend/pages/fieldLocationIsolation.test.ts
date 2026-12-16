import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/pages/FieldLocation.tsx'), 'utf8')

describe('field visit account and workspace isolation contract', () => {
  it('clears visits, team members and draft form state when the workspace changes', () => {
    expect(source).toContain('const lastLoadedScopeRef = useRef(`${userId}:${staff?.id || \'\'}:${staff?.business_id || \'\'}`)')
    expect(source).toContain('if (lastLoadedScopeRef.current !== scopeKey)')
    expect(source).toContain('setVisits([]); setTeam([]); setShowCreate(false); setBusyId(null)')
  })

  it('clears prior workspace data when the authenticated identity is unavailable', () => {
    expect(source).toContain('if (!session || !businessId || !staffId)')
    expect(source).toContain('setVisits([]); setTeam([]); setLoading(false)')
  })

  it('ignores responses from a previous workspace load', () => {
    expect(source).toContain('const loadRequestRef = useRef(0)')
    expect(source).toContain('const requestId = ++loadRequestRef.current')
    expect(source).toContain('if (requestId !== loadRequestRef.current) return')
    expect(source).toContain('if (requestId === loadRequestRef.current) setLoading(false)')
  })

  it('queries visits and team members using the captured business identifier', () => {
    expect(source).toContain(".eq('business_id', businessId)")
    expect(source).not.toContain(".eq('business_id', staff.business_id)")
  })

  it('stops queue replay if the signed-in account changes mid-sync', () => {
    expect(source).toContain('const activeUserIdRef = useRef(userId)')
    expect(source).toContain('if (activeUserIdRef.current !== userId) return')
  })

  it('refreshes the visible pending count when the signed-in account changes', () => {
    expect(source).toContain('setQueued(getPresenceQueue(userId).filter(x => x.kind.includes(\'visit\')).length)')
    expect(source).toContain('[flushQueue, load, session, userId]')
  })
  
  it('reports when an offline field event cannot be persisted locally', () => {
    expect(source).toContain('Offline storage is unavailable. This visit event was not saved')
    expect(source).toContain('Network interrupted and offline storage is unavailable')
  })

  it('binds visit actions to the assigned staff member and initiating workspace', () => {
    expect(source).toContain('visit.assigned_staff_id !== staff.id')
    expect(source).toContain('const actionScope = { userId, staffId: staff.id, businessId: staff.business_id }')
    expect(source).toContain('activeScopeRef.current.businessId !== actionScope.businessId')
  })

})
