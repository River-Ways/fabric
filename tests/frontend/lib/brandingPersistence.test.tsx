import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { act, renderHook, waitFor } from '@testing-library/react'

const { maybeSingle, upsert, deleteEq, selectEq, from } = vi.hoisted(() => {
  const maybeSingle = vi.fn()
  const upsert = vi.fn()
  const deleteEq = vi.fn()
  const selectEq = vi.fn()
  const from = vi.fn()
  return { maybeSingle, upsert, deleteEq, selectEq, from }
})

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    from,
    storage: { from: vi.fn() },
  },
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: { business_id: 'business-test' } }),
}))

import { BrandingProvider, useBranding } from '../../../src/lib/BrandingContext'

describe('BrandingProvider persistence', () => {
  beforeEach(() => {
    vi.useFakeTimers()
    maybeSingle.mockResolvedValue({ data: null, error: null })
    upsert.mockResolvedValue({ error: null })
    deleteEq.mockResolvedValue({ error: null })
    selectEq.mockReturnValue({ maybeSingle })
    from.mockImplementation((table: string) => ({
      select: vi.fn(() => ({ eq: selectEq })),
      upsert,
      delete: vi.fn(() => ({ eq: deleteEq })),
    }))
  })

  afterEach(() => {
    vi.clearAllTimers()
    vi.useRealTimers()
    vi.clearAllMocks()
  })

  it('persists the latest value after rapid consecutive updates', async () => {
    const { result } = renderHook(() => useBranding(), {
      wrapper: ({ children }) => <BrandingProvider>{children}</BrandingProvider>,
    })

    await act(async () => { await Promise.resolve() })
    await waitFor(() => expect(result.current.loading).toBe(false))

    act(() => {
      void result.current.updateBranding({ brand_name: 'First name' })
      void result.current.updateBranding({ primary_color: '#123456' })
      void result.current.updateBranding({ brand_name: 'Final name' })
    })

    await act(async () => { await vi.advanceTimersByTimeAsync(500) })

    expect(upsert).toHaveBeenCalledTimes(1)
    expect(upsert.mock.calls[0][0]).toMatchObject({
      business_id: 'business-test',
      brand_name: 'Final name',
      primary_color: '#123456',
    })
  })

  it('cancels a pending autosave when branding is reset', async () => {
    const { result } = renderHook(() => useBranding(), {
      wrapper: ({ children }) => <BrandingProvider>{children}</BrandingProvider>,
    })

    await act(async () => { await Promise.resolve() })
    await waitFor(() => expect(result.current.loading).toBe(false))

    act(() => { void result.current.updateBranding({ brand_name: 'Temporary name' }) })
    await act(async () => { await result.current.resetBranding() })
    await act(async () => { await vi.advanceTimersByTimeAsync(500) })

    expect(deleteEq).toHaveBeenCalledWith('business_id', 'business-test')
    expect(upsert).not.toHaveBeenCalled()
    expect(result.current.branding.brand_name).toBeNull()
  })
})
