import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { act, renderHook } from '@testing-library/react'

const { maybeSingle, upsert, deleteEq, selectEq, from, authState } = vi.hoisted(() => {
  const maybeSingle = vi.fn()
  const upsert = vi.fn()
  const deleteEq = vi.fn()
  const selectEq = vi.fn()
  const from = vi.fn()
  const authState = { staff: { business_id: 'business-test' }, activeBusinessId: 'business-test' }
  return { maybeSingle, upsert, deleteEq, selectEq, from, authState }
})

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    from,
    storage: { from: vi.fn() },
  },
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: authState.staff }),
}))

vi.mock('../../../src/lib/BusinessContext', () => ({
  useBusiness: () => ({ activeBusinessId: authState.activeBusinessId }),
}))

import { BrandingProvider, useBranding } from '../../../src/lib/BrandingContext'

describe('BrandingProvider persistence', () => {
  beforeEach(() => {
    authState.staff = { business_id: 'business-test' }
    authState.activeBusinessId = 'business-test'
    vi.useFakeTimers()
    maybeSingle.mockResolvedValue({ data: null, error: null })
    upsert.mockResolvedValue({ error: null })
    deleteEq.mockResolvedValue({ error: null })
    selectEq.mockReturnValue({ maybeSingle })
    from.mockImplementation(() => ({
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

  async function renderBrandingHook() {
    const rendered = renderHook(() => useBranding(), {
      wrapper: ({ children }) => <BrandingProvider>{children}</BrandingProvider>,
    })
    await act(async () => {
      await Promise.resolve()
      await Promise.resolve()
    })
    expect(rendered.result.current.loading).toBe(false)
    return rendered
  }

  it('persists the latest value after rapid consecutive updates', async () => {
    const { result } = await renderBrandingHook()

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

  it('waits for an in-flight save before deleting branding on reset', async () => {
    const { result } = await renderBrandingHook()
    let finishSave!: (value: { error: null }) => void
    upsert.mockImplementationOnce(() => new Promise(resolve => { finishSave = resolve }))

    act(() => { void result.current.updateBranding({ brand_name: 'In-flight name' }) })
    await act(async () => { await vi.advanceTimersByTimeAsync(500) })
    expect(upsert).toHaveBeenCalledTimes(1)

    let resetFinished = false
    const reset = result.current.resetBranding().then(() => { resetFinished = true })
    await act(async () => { await Promise.resolve() })
    expect(deleteEq).not.toHaveBeenCalled()
    expect(resetFinished).toBe(false)

    await act(async () => { finishSave({ error: null }); await reset })
    expect(deleteEq).toHaveBeenCalledWith('business_id', 'business-test')
    expect(resetFinished).toBe(true)
  })

  it('keeps the saving indicator active until a queued reset finishes', async () => {
    const { result } = await renderBrandingHook()
    let finishDelete!: (value: { error: null }) => void
    deleteEq.mockImplementationOnce(() => new Promise(resolve => { finishDelete = resolve }))

    let resetFinished = false
    let reset!: Promise<void>
    act(() => { reset = result.current.resetBranding().then(() => { resetFinished = true }) })
    await act(async () => { await Promise.resolve(); await Promise.resolve() })

    expect(result.current.saving).toBe(true)
    expect(deleteEq).toHaveBeenCalledWith('business_id', 'business-test')
    expect(resetFinished).toBe(false)

    await act(async () => { finishDelete({ error: null }); await reset })

    expect(result.current.saving).toBe(false)
    expect(resetFinished).toBe(true)
  })

  it('cancels pending autosaves and clears tenant branding when the workspace changes', async () => {
    const { result, rerender } = await renderBrandingHook()

    act(() => { void result.current.updateBranding({ brand_name: 'Workspace A draft' }) })
    authState.activeBusinessId = 'business-next'
    rerender()

    await act(async () => { await vi.advanceTimersByTimeAsync(500) })

    // The draft is flushed to the workspace where it was created, never the
    // newly selected workspace. The UI itself resets to the new tenant state.
    expect(upsert).toHaveBeenCalledTimes(1)
    expect(upsert.mock.calls[0][0]).toMatchObject({
      business_id: 'business-test',
      brand_name: 'Workspace A draft',
    })
    expect(result.current.branding.brand_name).toBeNull()
    expect(result.current.loading).toBe(false)
  })


  it('flushes pending branding edits when the provider unmounts', async () => {
    const { result, unmount } = await renderBrandingHook()

    act(() => { void result.current.updateBranding({ brand_name: 'Final workspace draft' }) })
    act(() => { unmount() })
    await act(async () => { await Promise.resolve(); await Promise.resolve() })

    expect(upsert).toHaveBeenCalledTimes(1)
    expect(upsert.mock.calls[0][0]).toMatchObject({
      business_id: 'business-test',
      brand_name: 'Final workspace draft',
    })
  })

  it('cancels a pending autosave when branding is reset', async () => {
    const { result } = await renderBrandingHook()

    act(() => { void result.current.updateBranding({ brand_name: 'Temporary name' }) })
    await act(async () => { await result.current.resetBranding() })
    await act(async () => { await vi.advanceTimersByTimeAsync(500) })

    expect(deleteEq).toHaveBeenCalledWith('business_id', 'business-test')
    expect(upsert).not.toHaveBeenCalled()
    expect(result.current.branding.brand_name).toBeNull()
  })
})
