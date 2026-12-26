import { describe, expect, it, vi } from 'vitest'

// classifyRpcError is pure. The Supabase client is an unrelated import-time
// side effect (it starts a refresh timer) that would otherwise hang the worker.
vi.mock('../../../src/lib/supabase', () => ({
  supabase: { rpc: vi.fn(), functions: { invoke: vi.fn() } },
}))

import { classifyRpcError } from '../../../src/lib/onboarding'

const FALLBACK = 'We could not finish setting up your workspace. Please try again. If it keeps happening, contact support.'

describe('classifyRpcError', () => {
  it('returns deliberate copy for an unrecognised failure instead of the raw text', () => {
    const raw = 'duplicate key value violates unique constraint "businesses_slug_key"'
    const result = classifyRpcError(raw)
    expect(result.ok).toBe(false)
    if (result.ok) return
    expect(result.reason).toBe('error')
    expect(result.message).toBe(FALLBACK)
    expect(result.message).not.toContain('businesses_slug_key')
  })

  it('does not echo SQL or row detail to the customer', () => {
    const raw = 'insert or update on table "staff" violates foreign key constraint "staff_business_id_fkey" DETAIL: Key (business_id)=(f2d580d1-…) is not present'
    const result = classifyRpcError(raw)
    if (result.ok) throw new Error('expected failure')
    expect(result.message).not.toContain('DETAIL')
    expect(result.message).not.toContain('f2d580d1')
    expect(result.message).not.toContain('staff_business_id_fkey')
  })

  it('still recognises an existing membership', () => {
    const result = classifyRpcError('User already belongs to a business')
    if (result.ok) throw new Error('expected failure')
    expect(result.reason).toBe('already_member')
  })

  it('still recognises an unconfigured deployment', () => {
    const byCode = classifyRpcError('anything', 'PGRST202')
    const byMessage = classifyRpcError('Could not find the function public.create_business_and_owner')
    if (byCode.ok || byMessage.ok) throw new Error('expected failure')
    expect(byCode.reason).toBe('unavailable')
    expect(byMessage.reason).toBe('unavailable')
  })

  it('never returns an empty message', () => {
    const result = classifyRpcError('')
    if (result.ok) throw new Error('expected failure')
    expect(result.message.trim().length).toBeGreaterThan(0)
  })
})
