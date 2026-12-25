import { describe, expect, it, vi } from 'vitest'
import { readFileSync } from 'node:fs'
import { acceptInviteFromCallback } from '../../../src/lib/inviteCallback'

describe('authenticated invitation callback', () => {
  it('accepts the URL token through the RPC without browser persistence', async () => {
    const rpc = vi.fn(async () => ({ error: null }))
    const result = await acceptInviteFromCallback(' invite-token-123 ', ' Ada Lovelace ', rpc)

    expect(result).toEqual({ ok: true })
    expect(rpc).toHaveBeenCalledOnce()
    expect(rpc).toHaveBeenCalledWith({
      p_token: 'invite-token-123',
      p_staff_name: 'Ada Lovelace',
    })
    expect(readFileSync('src/pages/Join.tsx', 'utf8')).not.toContain('avenize_pending_invite')
    expect(readFileSync('src/pages/Onboarding.tsx', 'utf8')).not.toContain('avenize_oauth_pending')
    expect(readFileSync('src/lib/attribution.ts', 'utf8')).toContain("'avenize_pending_invite'")
  })

  it('does not call the RPC with a blank invitation token', async () => {
    const rpc = vi.fn(async () => ({ error: null }))
    const result = await acceptInviteFromCallback('   ', 'Ada', rpc)
    expect(result).toEqual({ ok: false, reason: 'missing_token' })
    expect(rpc).not.toHaveBeenCalled()
  })

  it('returns the RPC failure without claiming invitation acceptance', async () => {
    const rpc = vi.fn(async () => ({ error: { message: 'Invite expired' } }))
    const result = await acceptInviteFromCallback('invite-token-123', 'Ada', rpc)
    expect(result).toEqual({ ok: false, reason: 'rpc_error', message: 'Invite expired' })
  })
})
