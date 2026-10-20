import { beforeEach, describe, expect, it, vi } from 'vitest'

const rpc = vi.hoisted(() => vi.fn())
vi.mock('./supabase', () => ({ supabase: { rpc } }))

const flush = async () => {
  await Promise.resolve()
  await Promise.resolve()
}

describe('security event logging diagnostics', () => {
  beforeEach(() => {
    rpc.mockReset()
    vi.restoreAllMocks()
    vi.resetModules()
  })

  it('does not warn when the RPC succeeds', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: null, error: null })
    const { logSecurityEvent } = await import('./authSecurity')
    logSecurityEvent('login_failed', 'person@example.com', false)
    await flush()
    expect(rpc).toHaveBeenCalledWith('log_security_event', expect.objectContaining({
      p_event_type: 'login_failed', p_success: false,
    }))
    expect(warning).not.toHaveBeenCalled()
  })

  it('warns without leaking caller email or server error on RPC failure', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: null, error: { message: 'private server details' } })
    const { logSecurityEvent } = await import('./authSecurity')
    logSecurityEvent('login_failed', 'private@example.com', false, { token: 'secret-value' })
    await flush()
    expect(warning).toHaveBeenCalled()
    const output = warning.mock.calls.flat().join(' ')
    expect(output).not.toContain('private@example.com')
    expect(output).not.toContain('private server details')
    expect(output).not.toContain('secret-value')
  })

  it('handles rejected RPC requests without an unhandled rejection', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockRejectedValue(new Error('private rejected details'))
    const { logSecurityEvent } = await import('./authSecurity')
    expect(() => logSecurityEvent('login_failed', 'person@example.com', false)).not.toThrow()
    await flush()
    expect(warning).toHaveBeenCalledOnce()
    expect(warning.mock.calls.flat().join(' ')).not.toContain('private rejected details')
  })
})
