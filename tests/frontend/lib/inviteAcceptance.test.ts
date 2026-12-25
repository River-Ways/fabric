import { beforeEach, describe, expect, it, vi } from 'vitest'
import { supabase } from '../../../src/lib/supabase'
import { acceptInviteAfterEmailConfirmation } from '../../../src/lib/inviteAcceptance'

vi.mock('../../../src/lib/supabase', () => ({
  supabase: { rpc: vi.fn() },
}))

describe('email-confirmation invite acceptance', () => {
  beforeEach(() => vi.clearAllMocks())

  it('accepts the URL token through the authenticated invite RPC without browser persistence', async () => {
    vi.mocked(supabase.rpc).mockResolvedValue({ data: [], error: null } as never)

    await acceptInviteAfterEmailConfirmation(' invite-token ', ' Ada Lovelace ')

    expect(supabase.rpc).toHaveBeenCalledWith('accept_invite', {
      p_token: 'invite-token',
      p_staff_name: 'Ada Lovelace',
    })
  })

  it('rejects an empty token before making a network call', async () => {
    await expect(acceptInviteAfterEmailConfirmation('  ', 'Ada')).rejects.toThrow('Invitation token is missing.')
    expect(supabase.rpc).not.toHaveBeenCalled()
  })

  it('surfaces RPC failures so the callback can show a recoverable message', async () => {
    vi.mocked(supabase.rpc).mockResolvedValue({ data: null, error: new Error('invite expired') } as never)

    await expect(acceptInviteAfterEmailConfirmation('invite-token', 'Ada')).rejects.toThrow('invite expired')
  })
})
