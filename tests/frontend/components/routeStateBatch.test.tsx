/**
 * Route-state contract for the surfaces fixed in the batch ErrorState pass.
 *
 * The route audit reads source markers, so it cannot tell a working error path
 * from a marker that was added and never wired. These tests therefore drive a
 * real failing request through MSW and assert the user-visible outcome: an
 * announced error state with a retry, and no database internals in the DOM.
 *
 * The host is deliberately matched with a pattern rather than
 * `https://*.supabase.co`, because the Supabase base URL is whatever
 * VITE_SUPABASE_URL happens to be — a hard-coded host silently stops matching
 * when the environment changes, and the request then falls through unhandled
 * while the test still looks like it is exercising the error path.
 */
import { describe, it, expect, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { http, HttpResponse } from 'msw'
import { server } from '../mocks/server'
import LabQC from '../../../src/pages/LabQC'
import Equipment from '../../../src/pages/Equipment'

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({
    staff: { id: 'staff-1', business_id: 'biz-1', role: 'owner', name: 'Test Owner' },
    session: { user: { id: 'u1' } },
  }),
}))

vi.mock('../../../src/components/Toast', () => ({
  useToast: () => ({ showToast: vi.fn() }),
}))

function renderPage(ui: React.ReactElement) {
  return render(<MemoryRouter>{ui}</MemoryRouter>)
}

describe('LabQC — error state contract (batch pass)', () => {
  it('shows an announced error with a retry when the read fails', async () => {
    server.use(
      http.get(/\/rest\/v1\/lab_samples/, () =>
        HttpResponse.json({ message: 'relation "lab_samples" does not exist' }, { status: 404 }),
      ),
    )
    renderPage(<LabQC />)

    const alert = await screen.findByRole('alert')
    expect(alert.textContent).toMatch(/could not load your lab samples/i)
    // recoverable: the user is offered a way out
    expect(screen.getByRole('button', { name: /try again|retry/i })).toBeTruthy()
    // plain business language: no transport or database internals
    expect(alert.textContent).not.toMatch(/PGRST|rest\/v1|relation|404|undefined/i)
  })
})

describe('Equipment — error state contract (batch pass)', () => {
  it('shows an announced error with a retry when the read fails', async () => {
    server.use(
      http.get(/\/rest\/v1\/equipment/, () =>
        HttpResponse.json({ message: 'permission denied for table equipment' }, { status: 403 }),
      ),
    )
    renderPage(<Equipment />)

    const alert = await screen.findByRole('alert')
    expect(alert.textContent).toMatch(/could not load your equipment/i)
    expect(screen.getByRole('button', { name: /try again|retry/i })).toBeTruthy()
    expect(alert.textContent).not.toMatch(/PGRST|rest\/v1|permission denied|403|undefined/i)
  })
})
