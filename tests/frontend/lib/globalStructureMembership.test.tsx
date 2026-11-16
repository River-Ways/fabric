import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { cleanup, render, screen, waitFor } from '@testing-library/react'
import GlobalStructureSection from '../../../src/components/GlobalStructureSection'
import { supabase } from '../../../src/lib/supabase'

vi.mock('../../../src/lib/BusinessContext', () => ({
  useBusiness: () => ({ activeBusinessId: 'business-1' }),
}))
vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ session: { user: { id: 'user-1' } } }),
}))
vi.mock('../../../src/lib/supabase', () => ({
  supabase: { from: vi.fn(), rpc: vi.fn() },
}))

function queryResult(result: unknown) {
  const builder: Record<string, any> = {}
  builder.select = vi.fn(() => builder)
  builder.eq = vi.fn(() => builder)
  builder.order = vi.fn(() => Promise.resolve(result))
  builder.maybeSingle = vi.fn(() => Promise.resolve(result))
  return builder
}

describe('GlobalStructureSection authorization failures', () => {
  beforeEach(() => {
    vi.mocked(supabase.from).mockImplementation((table: string) => {
      if (table === 'businesses') return queryResult({ data: { organization_id: 'org-1' }, error: null }) as never
      if (table === 'organizations') return queryResult({ data: { country_code: 'NG', default_currency_code: 'NGN', default_timezone: 'Africa/Lagos' }, error: null }) as never
      if (table === 'organization_memberships') return queryResult({ data: null, error: { message: 'membership lookup denied' } }) as never
      return queryResult({ data: [], error: null }) as never
    })
    vi.mocked(supabase.rpc).mockResolvedValue({ data: [], error: null } as never)
  })

  afterEach(() => {
    cleanup()
    vi.clearAllMocks()
  })

  it('fails closed and explains when organization membership cannot be verified', async () => {
    render(<GlobalStructureSection />)

    expect(await screen.findByText('Global structure unavailable')).toBeInTheDocument()
    expect(screen.getByText(/Could not verify organization membership: membership lookup denied/i)).toBeInTheDocument()
    await waitFor(() => expect(supabase.rpc).not.toHaveBeenCalled())
  })
})
