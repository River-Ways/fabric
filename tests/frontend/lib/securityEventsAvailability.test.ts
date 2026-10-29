import { describe, expect, it, vi, beforeEach } from 'vitest'

// P1 honesty lock.
//
// The Account Security panel renders "No sign-in activity recorded yet" when the
// event list is empty. That is a real, reassuring claim — but only if the source
// was actually read. `my_security_events` does not exist on the live database
// (verified directly: to_regprocedure returns null), so the fetch failed and the
// panel asserted a clean account history it could not vouch for.
//
// Rule: "we could not check" must never render as "there is nothing to see".

let rpcError: unknown = null
let rpcData: unknown = []

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    rpc: vi.fn(() => Promise.resolve({ data: rpcData, error: rpcError })),
  },
}))

import { fetchMySecurityEvents } from '../../../src/lib/securityEvents'

beforeEach(() => {
  rpcError = null
  rpcData = []
})

describe('security events availability is distinguishable from emptiness', () => {
  it('reports ok:false when the RPC is absent, rather than an empty success', async () => {
    rpcError = { code: 'PGRST202', message: 'Could not find the function public.my_security_events(p_limit)' }
    const result = await fetchMySecurityEvents(50)
    expect(result.ok).toBe(false)
    expect(result.events).toEqual([])
  })

  it('reports ok:true with zero events only when the read actually succeeded', async () => {
    rpcData = []
    const result = await fetchMySecurityEvents(50)
    expect(result.ok).toBe(true)
    expect(result.events).toEqual([])
  })

  it('passes through real events', async () => {
    rpcData = [{ id: 'e1', event_type: 'login_failed', success: false, created_at: '2026-01-01', metadata: {} }]
    const result = await fetchMySecurityEvents(50)
    expect(result.ok).toBe(true)
    expect(result.events).toHaveLength(1)
    expect(result.events[0].event_type).toBe('login_failed')
  })

  it('the panel source distinguishes the two states in its markup', async () => {
    const fs = await import('node:fs')
    const src = fs.readFileSync('src/pages/SecuritySettings.tsx', 'utf8')
    // The unavailable branch must exist and must not reuse the empty-state claim.
    expect(src).toMatch(/Sign-in activity is unavailable right now/)
    expect(src).toMatch(/unknown rather than empty/)
    // And the reassuring claim must be gated on availability, not shown blindly.
    const idx = src.indexOf('No sign-in activity recorded yet')
    const gate = src.lastIndexOf('securityEventsAvailable ?', idx)
    expect(gate).toBeGreaterThan(-1)
  })
})
