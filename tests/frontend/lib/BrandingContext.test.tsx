import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { act, fireEvent, render, screen } from '@testing-library/react'
import { BrandingProvider, useBranding } from '../../../src/lib/BrandingContext'

const { upsertMock } = vi.hoisted(() => ({ upsertMock: vi.fn() }))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: { business_id: 'business-one' } }),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    from: vi.fn(() => ({
      select: () => ({
        eq: () => ({
          maybeSingle: async () => ({ data: null, error: null }),
        }),
      }),
      upsert: upsertMock,
    })),
  },
}))

function RapidBrandingUpdates() {
  const { updateBranding, loading } = useBranding()
  return (
    <>
      <span>{loading ? 'loading' : 'ready'}</span>
      <button
      type="button"
      onClick={() => {
        void updateBranding({ brand_name: 'Avenize Services' })
        void updateBranding({ tagline: 'Work clearly. Grow confidently.' })
      }}
    >
      Apply rapid updates
      </button>
    </>
  )
}

describe('BrandingProvider autosave', () => {
  beforeEach(() => {
    vi.useFakeTimers()
    upsertMock.mockReset()
    upsertMock.mockResolvedValue({ error: null })
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  it('persists all rapid updates from the latest pending branding state', async () => {
    render(
      <BrandingProvider>
        <RapidBrandingUpdates />
      </BrandingProvider>,
    )

    await act(async () => { await Promise.resolve(); await Promise.resolve() })
    expect(screen.getByText('ready')).toBeInTheDocument()

    fireEvent.click(screen.getByRole('button', { name: 'Apply rapid updates' }))

    await act(async () => {
      vi.advanceTimersByTime(500)
      await Promise.resolve()
    })

    expect(upsertMock).toHaveBeenCalledTimes(1)
    expect(upsertMock).toHaveBeenCalledWith(
      expect.objectContaining({
        business_id: 'business-one',
        brand_name: 'Avenize Services',
        tagline: 'Work clearly. Grow confidently.',
      }),
    )
  })
})
