import { describe, expect, it, vi, beforeEach, afterEach } from 'vitest'
import { render, screen, cleanup, waitFor, fireEvent } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

// P0 data-integrity lock.
//
// Date of birth and emergency contact are not part of the readable staff row;
// they come from the `staff_hr_sensitive` RPC. That RPC does not exist on the
// live database (verified directly: to_regprocedure returns null), so the read
// failed and left both fields as empty strings. The save path then wrote
// `date_of_birth: null, emergency_contact: null` on EVERY profile save,
// silently erasing stored values.
//
// The rule this locks: an unavailable source means UNKNOWN, not empty. The save
// must omit those columns rather than null them.

const savedUpdates: Array<Record<string, unknown>> = []
let hrRpcResult: { data: unknown; error: unknown }

vi.mock('../../../src/lib/supabase', () => {
  const staffRow = {
    id: 's1', business_id: 'b1', user_id: 'u1', full_name: 'Ada Obi', name: 'Ada Obi',
    phone: '080', job_title: 'CTO', department: 'Engineering', pronouns: 'she/her',
    bio: 'bio', hobbies: 'hobbies', location: 'Lagos', role: 'owner',
    user: { email: 'ada@example.com' },
  }
  // A chainable stand-in: every builder method returns the same object and the
  // object is awaitable, which is what supabase-js builders actually are.
  function chain(result: unknown) {
    const q: Record<string, unknown> = {}
    const self = () => q
    for (const m of ['select', 'eq', 'neq', 'in', 'order', 'limit', 'is', 'not', 'gte', 'lte']) {
      q[m] = vi.fn(self)
    }
    q.maybeSingle = vi.fn(() => Promise.resolve(result))
    q.single = vi.fn(() => Promise.resolve(result))
    q.then = (resolve: (v: unknown) => unknown) => Promise.resolve(result).then(resolve)
    return q
  }
  return {
    supabase: {
      from: vi.fn((table: string) => {
        const q = chain({ data: table === 'staff' ? staffRow : [], error: null })
        q.update = vi.fn((row: Record<string, unknown>) => {
          savedUpdates.push(row)
          return chain({ data: null, error: null })
        })
        q.insert = vi.fn(() => chain({ data: null, error: null }))
        return q
      }),
      rpc: vi.fn((name: string) =>
        name === 'staff_hr_sensitive'
          ? Promise.resolve(hrRpcResult)
          : Promise.resolve({ data: null, error: null }),
      ),
      auth: {
        getUserIdentities: vi.fn(() => Promise.resolve({ data: { identities: [] }, error: null })),
        updateUser: vi.fn(() => Promise.resolve({ data: {}, error: null })),
      },
      storage: { from: vi.fn(() => ({ getPublicUrl: () => ({ data: { publicUrl: 'x' } }) })) },
    },
  }
})

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({
    staff: {
      id: 's1', business_id: 'b1', user_id: 'u1', full_name: 'Ada Obi', name: 'Ada Obi',
      phone: '080', job_title: 'CTO', department: 'Engineering', role: 'owner',
      pronouns: 'she/her', bio: 'bio', hobbies: 'hobbies', location: 'Lagos',
      user: { email: 'ada@example.com' },
    },
    refreshStaff: vi.fn(),
  }),
}))

vi.mock('../../../src/lib/useWorkspaceSelection', () => ({
  useWorkspaceSelection: () => ({ selectedTools: [], toggleTool: vi.fn(), selectionCompleted: true }),
}))
vi.mock('../../../src/components/AvenizeDialog', () => ({
  useAvenizeDialog: () => ({ confirm: vi.fn(() => Promise.resolve(false)) }),
}))

import Profile from '../../../src/pages/Profile'

beforeEach(() => {
  savedUpdates.length = 0
  hrRpcResult = { data: null, error: { code: 'PGRST202', message: 'Could not find the function public.staff_hr_sensitive' } }
})
afterEach(cleanup)

describe('profile save never erases unreadable HR fields', () => {
  it('omits date_of_birth and emergency_contact when the source RPC is unavailable', async () => {
    render(<MemoryRouter><Profile /></MemoryRouter>)
    await waitFor(() => expect(screen.getByDisplayValue('Ada Obi')).toBeTruthy())

    fireEvent.click(screen.getByRole('button', { name: /Save/i }))

    await waitFor(() => expect(savedUpdates.length).toBeGreaterThan(0))
    const row = savedUpdates[0]
    // The defect: these were present as null on every save.
    expect(row, 'date_of_birth must not be written when unread').not.toHaveProperty('date_of_birth')
    expect(row, 'emergency_contact must not be written when unread').not.toHaveProperty('emergency_contact')
    // Ordinary fields still save.
    expect(row).toHaveProperty('full_name', 'Ada Obi')
    expect(row).toHaveProperty('department', 'Engineering')
  })

  it('writes them once the values are actually known', async () => {
    hrRpcResult = { data: [{ date_of_birth: '1990-05-04', emergency_contact: 'Bola 0803' }], error: null }
    render(<MemoryRouter><Profile /></MemoryRouter>)
    await waitFor(() => expect(screen.getByDisplayValue('Ada Obi')).toBeTruthy())

    fireEvent.click(screen.getByRole('button', { name: /Save/i }))

    await waitFor(() => expect(savedUpdates.length).toBeGreaterThan(0))
    expect(savedUpdates[0]).toHaveProperty('date_of_birth', '1990-05-04')
    expect(savedUpdates[0]).toHaveProperty('emergency_contact', 'Bola 0803')
  })

  it('does not invite the user to edit a field the workspace cannot store', async () => {
    render(<MemoryRouter><Profile /></MemoryRouter>)
    await waitFor(() => expect(screen.getByDisplayValue('Ada Obi')).toBeTruthy())
    // The field must be disabled, not silently discarded after typing.
    await waitFor(() => {
      const dob = document.querySelector('input[type="date"]') as HTMLInputElement
      expect(dob.disabled).toBe(true)
    })
  })
})
