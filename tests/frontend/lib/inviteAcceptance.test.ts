import { describe, expect, it, vi } from 'vitest'
import { acceptConfirmedInvite } from '../../../src/lib/inviteAcceptance'

describe('acceptConfirmedInvite', () => {
  it('sends the callback token and provider full name to the existing RPC', async () => {
    const rpc = vi.fn(async (_name: 'accept_invite', _args: { p_token: string; p_staff_name: string }) => ({
      error: null as { message: string } | null,
    }))

    const result = await acceptConfirmedInvite(
      { rpc },
      'opaque-invite-token',
      { user_metadata: { full_name: 'Ada Lovelace', name: 'Ada' } },
    )

    expect(rpc).toHaveBeenCalledOnce()
    expect(rpc).toHaveBeenCalledWith('accept_invite', {
      p_token: 'opaque-invite-token',
      p_staff_name: 'Ada Lovelace',
    })
    expect(result.error).toBeNull()
  })

  it('uses an empty staff name when the provider has no profile name', async () => {
    const rpc = vi.fn(async (_name: 'accept_invite', _args: { p_token: string; p_staff_name: string }) => ({
      error: null as { message: string } | null,
    }))

    await acceptConfirmedInvite({ rpc }, 'opaque-token', {})

    expect(rpc).toHaveBeenCalledWith('accept_invite', {
      p_token: 'opaque-token',
      p_staff_name: '',
    })
  })

  it('falls back to the provider name and returns RPC errors unchanged', async () => {
    const rpcError = { message: 'Invitation has expired' }
    const rpc = vi.fn(async (_name: 'accept_invite', _args: { p_token: string; p_staff_name: string }) => ({
      error: rpcError,
    }))

    const result = await acceptConfirmedInvite(
      { rpc },
      'expired-token',
      { user_metadata: { name: 'Grace Hopper' } },
    )

    expect(rpc).toHaveBeenCalledWith('accept_invite', {
      p_token: 'expired-token',
      p_staff_name: 'Grace Hopper',
    })
    expect(result.error).toBe(rpcError)
  })
})
