import { describe, expect, it, vi } from 'vitest'
import { hasPlatformAdminAuthorization } from '../../supabase/functions/_shared/platform-billing-authorization'

describe('platform billing authorization', () => {
  it('allows only an explicit platform-admin result', async () => {
    const client = { rpc: vi.fn().mockResolvedValue({ data: true, error: null }) }
    await expect(hasPlatformAdminAuthorization(client)).resolves.toBe(true)
    expect(client.rpc).toHaveBeenCalledOnce()
    expect(client.rpc).toHaveBeenCalledWith('is_platform_admin')
  })

  it('rejects an ordinary business owner even if their business role is owner', async () => {
    const client = { rpc: vi.fn().mockResolvedValue({ data: false, error: null }) }
    await expect(hasPlatformAdminAuthorization(client)).resolves.toBe(false)
  })

  it('fails closed if the authorization RPC errors', async () => {
    const client = { rpc: vi.fn().mockResolvedValue({ data: true, error: new Error('denied') }) }
    await expect(hasPlatformAdminAuthorization(client)).resolves.toBe(false)
  })

  it('fails closed if the authorization RPC throws', async () => {
    const client = { rpc: vi.fn().mockRejectedValue(new Error('network error')) }
    await expect(hasPlatformAdminAuthorization(client)).resolves.toBe(false)
  })

  it('rejects truthy values that are not the boolean true', async () => {
    const client = { rpc: vi.fn().mockResolvedValue({ data: 'true', error: null }) }
    await expect(hasPlatformAdminAuthorization(client)).resolves.toBe(false)
  })
})
