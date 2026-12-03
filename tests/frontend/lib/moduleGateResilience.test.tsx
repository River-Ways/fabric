import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { act, cleanup, renderHook, waitFor } from '@testing-library/react'

const { rpc, auth } = vi.hoisted(() => ({
  rpc: vi.fn(),
  auth: { businessId: '11111111-1111-1111-1111-111111111111' },
}))

vi.mock('../../../src/lib/supabase', () => ({ supabase: { rpc } }))
vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: { business_id: auth.businessId } }),
}))

import {
  clearModuleAccessCache,
  useAccessibleModules,
  useModuleAccess,
} from '../../../src/lib/useModuleAccess'

const ALLOWED = { data: { can_access: true, entitled: true, ready: true }, error: null }
const DENIED = { data: { can_access: false, entitled: false, ready: true }, error: null }

function transientFailure() {
  return { data: null, error: { code: 'PGRST500', message: 'network unavailable' } }
}

function missingFunction() {
  return { data: null, error: { code: 'PGRST202', message: 'no matches were found in the schema cache' } }
}

describe('module access resilience', () => {
  beforeEach(() => {
    rpc.mockReset()
    auth.businessId = '11111111-1111-1111-1111-111111111111'
    clearModuleAccessCache()
  })

  afterEach(() => {
    cleanup()
    clearModuleAccessCache()
  })

  it('does not cache a transient failure as an entitlement denial', async () => {
    rpc.mockResolvedValueOnce(transientFailure())

    const first = renderHook(() => useModuleAccess('crm'))
    await waitFor(() => expect(first.result.current.loading).toBe(false))
    expect(first.result.current.can_access).toBe(false)
    expect(first.result.current.errorKind).toBe('transient')
    expect(first.result.current.error).toBeTruthy()
    first.unmount()

    rpc.mockResolvedValueOnce(ALLOWED)
    const second = renderHook(() => useModuleAccess('crm'))
    await waitFor(() => expect(second.result.current.loading).toBe(false))
    expect(second.result.current.can_access).toBe(true)
    expect(second.result.current.error).toBeNull()
    expect(rpc).toHaveBeenCalledTimes(2)
  })

  it('caches a verified denial', async () => {
    rpc.mockResolvedValueOnce(DENIED)

    const first = renderHook(() => useModuleAccess('crm'))
    await waitFor(() => expect(first.result.current.loading).toBe(false))
    expect(first.result.current.can_access).toBe(false)
    expect(first.result.current.error).toBeNull()
    first.unmount()

    const second = renderHook(() => useModuleAccess('crm'))
    await waitFor(() => expect(second.result.current.loading).toBe(false))
    expect(second.result.current.can_access).toBe(false)
    expect(second.result.current.error).toBeNull()
    expect(rpc).toHaveBeenCalledTimes(1)
  })

  it('distinguishes a missing RPC and recovers through retry', async () => {
    rpc.mockResolvedValueOnce(missingFunction())

    const hook = renderHook(() => useModuleAccess('crm'))
    await waitFor(() => expect(hook.result.current.loading).toBe(false))
    expect(hook.result.current.errorKind).toBe('missing')
    expect(hook.result.current.can_access).toBe(false)
    expect(rpc).toHaveBeenCalledTimes(1)

    rpc.mockResolvedValueOnce(ALLOWED)
    act(() => hook.result.current.retry())
    await waitFor(() => expect(hook.result.current.can_access).toBe(true))
    expect(hook.result.current.error).toBeNull()
    expect(rpc).toHaveBeenCalledTimes(2)
  })

  it('does not reuse one business decision for another business', async () => {
    rpc.mockResolvedValueOnce(ALLOWED)
    const hook = renderHook(() => useModuleAccess('crm'))
    await waitFor(() => expect(hook.result.current.can_access).toBe(true))

    auth.businessId = '22222222-2222-2222-2222-222222222222'
    rpc.mockResolvedValueOnce(DENIED)
    hook.rerender()

    await waitFor(() => expect(rpc).toHaveBeenCalledTimes(2))
    expect(rpc.mock.calls[1][1]).toMatchObject({
      p_business_id: '22222222-2222-2222-2222-222222222222',
      p_module_key: 'crm',
    })
    await waitFor(() => expect(hook.result.current.can_access).toBe(false))
  })

  it('shares one in-flight request between concurrent consumers', async () => {
    let resolve!: (value: typeof ALLOWED) => void
    rpc.mockReturnValueOnce(new Promise((done) => { resolve = done }))

    const first = renderHook(() => useModuleAccess('crm'))
    const second = renderHook(() => useModuleAccess('crm'))
    await waitFor(() => expect(rpc).toHaveBeenCalledTimes(1))

    resolve(ALLOWED)
    await waitFor(() => expect(first.result.current.can_access).toBe(true))
    await waitFor(() => expect(second.result.current.can_access).toBe(true))
    expect(rpc).toHaveBeenCalledTimes(1)
  })

  it('clears cached authorization on sign-out', async () => {
    rpc.mockResolvedValueOnce(ALLOWED)
    const first = renderHook(() => useModuleAccess('crm'))
    await waitFor(() => expect(first.result.current.can_access).toBe(true))
    first.unmount()

    clearModuleAccessCache()
    rpc.mockResolvedValueOnce(ALLOWED)
    const second = renderHook(() => useModuleAccess('crm'))
    await waitFor(() => expect(second.result.current.can_access).toBe(true))
    expect(rpc).toHaveBeenCalledTimes(2)
  })

  it('accepts the canonical list shape without a can_access column', async () => {
    rpc.mockResolvedValueOnce({
      data: [{ module_key: 'crm', entitled: true, ready: true }],
      error: null,
    })

    const hook = renderHook(() => useAccessibleModules())
    await waitFor(() => expect(hook.result.current.loading).toBe(false))
    expect(hook.result.current.modules.has('crm')).toBe(true)
  })

  it('repopulates accessible modules after a transient failure', async () => {
    rpc.mockRejectedValueOnce(new Error('offline'))

    const hook = renderHook(() => useAccessibleModules())
    await waitFor(() => expect(hook.result.current.loading).toBe(false))
    expect(hook.result.current.modules.size).toBe(0)
    expect(hook.result.current.errorKind).toBe('transient')

    rpc.mockResolvedValueOnce({
      data: [{ module_key: 'crm', can_access: true, entitled: true, ready: true }],
      error: null,
    })
    act(() => hook.result.current.retry())

    await waitFor(() => expect(hook.result.current.modules.has('crm')).toBe(true))
    expect(hook.result.current.error).toBeNull()
  })
})
