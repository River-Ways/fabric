import { describe, expect, it, vi, beforeEach, afterEach } from 'vitest'
import { render, screen, cleanup, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

// The P0 this locks: the staff selector queried `staff.functional_role_id`,
// which the live table does not have. PostgREST answers 42703 and rejects the
// WHOLE query, so the directory rendered as an empty list — indistinguishable
// from "you have no team". The read must now surface the failure instead.

const schemaError = {
  code: '42703',
  message: 'column staff.functional_role_id does not exist',
  details: null,
  hint: null,
}

const staffRows = [
  {
    id: 's1',
    business_id: 'b1',
    user_id: 'u1',
    name: 'Ada Obi',
    email: 'ada@example.com',
    role: 'owner',
    full_name: 'Ada Obi',
    created_at: '2026-01-01T00:00:00Z',
  },
]

let staffResult: { data: unknown[] | null; error: unknown }

function makeQuery() {
  const q: Record<string, unknown> = {}
  const chain = () => q
  Object.assign(q, {
    select: vi.fn(chain),
    eq: vi.fn(chain),
    in: vi.fn(chain),
    order: vi.fn(chain),
    limit: vi.fn(() => Promise.resolve(staffResult)),
    maybeSingle: vi.fn(() => Promise.resolve({ data: null, error: null })),
    then: (resolve: (v: unknown) => unknown) => Promise.resolve(staffResult).then(resolve),
  })
  return q
}

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    from: vi.fn(() => makeQuery()),
    rpc: vi.fn(() => Promise.resolve({ data: [], error: null })),
    auth: { getSession: vi.fn(() => Promise.resolve({ data: { session: null } })) },
  },
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({
    staff: { id: 's1', business_id: 'b1', role: 'owner' },
    canManageStaff: true,
  }),
  MEMBER_KIND_CONFIG: {},
  memberKindLabel: (k: string) => k,
}))

vi.mock('../../../src/components/Toast', () => ({ useToast: () => ({ showToast: vi.fn() }) }))
vi.mock('../../../src/lib/useEntitlement', () => ({
  useTeamLimit: () => ({ canAddMember: true, currentCount: 1, limit: 10, loading: false }),
}))
vi.mock('../../../src/components/FeatureSuggestions', () => ({ default: () => null }))
vi.mock('../../../src/lib/businessOS', () => ({
  createInvite: vi.fn(),
  revokeInvite: vi.fn(),
  fetchPendingInvites: vi.fn(() => Promise.resolve([])),
  setMemberKind: vi.fn(),
}))

import People from '../../../src/pages/People'

beforeEach(() => { staffResult = { data: staffRows, error: null } })
afterEach(cleanup)

describe('staff directory surfaces schema failures instead of an empty list', () => {
  it('renders the members when the read succeeds', async () => {
    render(<MemoryRouter><People /></MemoryRouter>)
    await waitFor(() => expect(screen.getByText('Ada Obi')).toBeTruthy())
  })

  it('shows a visible error when the staff read fails with a schema error', async () => {
    staffResult = { data: null, error: schemaError }
    render(<MemoryRouter><People /></MemoryRouter>)
    // The defect was that this rendered as an empty directory with no signal.
    await waitFor(() =>
      expect(screen.getByText(/directory is unavailable/i)).toBeTruthy(),
    )
    expect(screen.queryByText('Ada Obi')).toBeNull()
  })

  it('does not convert a permission failure into a successful empty directory', async () => {
    staffResult = { data: null, error: { code: '42501', message: 'permission denied for table staff' } }
    render(<MemoryRouter><People /></MemoryRouter>)
    await waitFor(() =>
      expect(screen.getByText(/directory is unavailable/i)).toBeTruthy(),
    )
  })
})
