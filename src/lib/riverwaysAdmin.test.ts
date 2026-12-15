import { beforeEach, describe, expect, it, vi } from 'vitest'

const rpc = vi.hoisted(() => vi.fn())
vi.mock('./supabase', () => ({ supabase: { rpc } }))

import { getRiverwaysAdminOverview, isRiverwaysAdmin } from './riverwaysAdmin'

describe('Riverways admin authorization gate', () => {
  beforeEach(() => rpc.mockReset())

  it('denies access when the RPC explicitly returns false', async () => {
    rpc.mockResolvedValue({ data: false, error: null })
    await expect(isRiverwaysAdmin()).resolves.toBe(false)
  })

  it('allows the UI to continue only when the RPC explicitly returns true', async () => {
    rpc.mockResolvedValue({ data: true, error: null })
    await expect(isRiverwaysAdmin()).resolves.toBe(true)
  })

  it('does not treat an authorization lookup failure as an ordinary denial', async () => {
    const error = new Error('Authorization service unavailable')
    rpc.mockResolvedValue({ data: null, error })
    await expect(isRiverwaysAdmin()).rejects.toBe(error)
  })

  it('does not authorize null or unexpected RPC responses', async () => {
    rpc.mockResolvedValue({ data: null, error: null })
    await expect(isRiverwaysAdmin()).resolves.toBe(false)
  })

  it('returns the actual production admin overview contract', async () => {
    const valid = {
      authorized: true, businesses: 3, staff: 7, integrations_ok: 2,
      integrations_total: 3, open_incidents: 1, recent_errors: [],
    }
    rpc.mockResolvedValue({ data: valid, error: null })
    await expect(getRiverwaysAdminOverview()).resolves.toEqual(valid)
  })

  it.each([
    null,
    { authorized: false },
    { authorized: true },
    { authorized: true, businesses: 3, staff: 7, integrations_ok: 4,
      integrations_total: 3, open_incidents: 0, recent_errors: [] },
    { authorized: true, businesses: 3, staff: 7, integrations_ok: 2,
      integrations_total: 3, open_incidents: -1, recent_errors: [] },
  ])('rejects malformed or unauthorized admin overview: %j', async (data) => {
    rpc.mockResolvedValue({ data, error: null })
    await expect(getRiverwaysAdminOverview()).rejects.toThrow('unavailable or incomplete')
  })

  it('propagates overview failures instead of showing false healthy data', async () => {
    const error = new Error('Overview unavailable')
    rpc.mockResolvedValue({ data: null, error })
    await expect(getRiverwaysAdminOverview()).rejects.toBe(error)
  })
})
