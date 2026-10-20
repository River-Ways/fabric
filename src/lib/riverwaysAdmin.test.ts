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

  it('propagates overview failures instead of showing false healthy data', async () => {
    const error = new Error('Overview unavailable')
    rpc.mockResolvedValue({ data: null, error })
    await expect(getRiverwaysAdminOverview()).rejects.toBe(error)
  })
})
