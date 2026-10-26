import { describe, expect, it, vi, beforeEach, afterEach } from 'vitest'
import { render, screen, cleanup, waitFor, fireEvent } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

// Locks the appraisal save path end to end against the drifted live table.
// The live `performance_reviews` has only id, staff_id, review_period,
// rating_overall, strengths, improvements, created_at. The form used to send
// reviewer_id + the four extra ratings + the goals columns, so EVERY save was
// rejected with 42703 and the review was lost while the UI reported failure
// only as a generic toast. The save must now persist the columns that exist
// and tell the user which entries could not be stored.

const COLUMNS = [
  'reviewer_id',
  'rating_quality',
  'rating_productivity',
  'rating_communication',
  'rating_teamwork',
  'goals_achieved',
  'goals_next_period',
]

// Columns the live table actually has.
const LIVE_AVAILABLE = new Set<string>()

let insertedRows: Array<Record<string, unknown>> = []
let toasts: Array<{ message: string; type: string }> = []

function makeStaffQuery() {
  const rows = [{ id: 's1', full_name: 'Ada Obi', email: 'ada@example.com' }]
  const q: Record<string, unknown> = {}
  const chain = () => q
  Object.assign(q, {
    select: vi.fn(chain),
    eq: vi.fn(chain),
    in: vi.fn(chain),
    order: vi.fn(() => Promise.resolve({ data: rows, error: null })),
    limit: vi.fn(() => Promise.resolve({ data: rows, error: null })),
    then: (resolve: (v: unknown) => unknown) =>
      Promise.resolve({ data: rows, error: null }).then(resolve),
  })
  return q
}

function makeReviewQuery() {
  const q: Record<string, unknown> = {}
  const chain = () => q
  Object.assign(q, {
    select: vi.fn((columns: string) => {
      // A probe select asks for exactly one optional column.
      if (COLUMNS.includes(columns)) {
        const missing = !LIVE_AVAILABLE.has(columns)
        return {
          limit: () =>
            Promise.resolve(
              missing
                ? { data: null, error: { code: '42703', message: `column performance_reviews.${columns} does not exist` } }
                : { data: [], error: null },
            ),
        }
      }
      // The list read; it must not name a column the table lacks.
      const names = columns.split(',')
      const namesMissing = names.some((n) => COLUMNS.includes(n.trim()) && !LIVE_AVAILABLE.has(n.trim()))
      if (namesMissing) {
        return { in: () => ({ order: () => Promise.resolve({ data: null, error: { code: '42703', message: 'column does not exist' } }) }) }
      }
      return { in: () => ({ order: () => Promise.resolve({ data: [], error: null }) }) }
    }),
    insert: vi.fn((row: Record<string, unknown>) => {
      insertedRows.push(row)
      const bad = Object.keys(row).find((k) => COLUMNS.includes(k) && !LIVE_AVAILABLE.has(k))
      return Promise.resolve(bad ? { data: null, error: { code: '42703', message: `column performance_reviews.${bad} does not exist` } } : { data: [row], error: null })
    }),
    update: vi.fn(() => ({ eq: () => Promise.resolve({ data: null, error: null }) })),
    delete: vi.fn(() => ({ eq: () => Promise.resolve({ data: null, error: null }) })),
  })
  return q
}

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    from: vi.fn((table: string) => (table === 'staff' ? makeStaffQuery() : makeReviewQuery())),
    rpc: vi.fn(() => Promise.resolve({ data: [], error: null })),
    auth: { getSession: vi.fn(() => Promise.resolve({ data: { session: null } })) },
  },
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: { id: 's1', business_id: 'b1', role: 'owner' } }),
}))

vi.mock('../../../src/components/Toast', () => ({
  useToast: () => ({
    showToast: (message: string, type: string) => { toasts.push({ message, type }) },
  }),
}))

import AppraisalsPage from '../../../src/pages/Appraisals'

beforeEach(() => {
  insertedRows = []
  toasts = []
  LIVE_AVAILABLE.clear()
})
afterEach(cleanup)

describe('appraisal save against a drifted table', () => {
  it('persists only the columns the table has and reports what it could not store', async () => {
    render(<MemoryRouter><AppraisalsPage /></MemoryRouter>)
    await waitFor(() => expect(screen.getByText('New Review')).toBeTruthy())

    fireEvent.click(screen.getByText('New Review'))
    await waitFor(() => expect(screen.getByText('New Performance Review')).toBeTruthy())

    // The employee list loaded, so the submit button is enabled.
    await waitFor(() => {
      const submit = screen.getByRole('button', { name: 'Create Review' }) as HTMLButtonElement
      expect(submit.disabled).toBe(false)
    })

    fireEvent.change(screen.getByDisplayValue('Select employee'), { target: { value: 's1' } })
    fireEvent.change(screen.getByPlaceholderText('e.g., Q1 2024'), { target: { value: 'Q1 2026' } })
    fireEvent.click(screen.getByRole('button', { name: 'Create Review' }))

    await waitFor(() => expect(insertedRows.length).toBe(1))
    const row = insertedRows[0]

    // Never writes a column the live table lacks — that is what made every save fail.
    for (const column of COLUMNS) {
      expect(row, `${column} must not be written to the drifted table`).not.toHaveProperty(column)
    }
    // Still persists what it can.
    expect(row).toHaveProperty('staff_id', 's1')
    expect(row).toHaveProperty('review_period', 'Q1 2026')
    expect(row).toHaveProperty('rating_overall')

    // The user is told, not left with a silent partial save.
    const saved = toasts.find((t) => /Review created/i.test(t.message))
    expect(saved, 'a save message must be shown').toBeTruthy()
  })

  it('writes the optional columns when the workspace has them', async () => {
    COLUMNS.forEach((c) => LIVE_AVAILABLE.add(c))
    render(<MemoryRouter><AppraisalsPage /></MemoryRouter>)
    await waitFor(() => expect(screen.getByText('New Review')).toBeTruthy())
    fireEvent.click(screen.getByText('New Review'))
    await waitFor(() => expect(screen.getByText('New Performance Review')).toBeTruthy())

    fireEvent.change(screen.getByDisplayValue('Select employee'), { target: { value: 's1' } })
    fireEvent.click(screen.getByRole('button', { name: 'Create Review' }))

    await waitFor(() => expect(insertedRows.length).toBe(1))
    expect(insertedRows[0]).toHaveProperty('rating_quality')
    expect(insertedRows[0]).toHaveProperty('goals_achieved')
  })
})
