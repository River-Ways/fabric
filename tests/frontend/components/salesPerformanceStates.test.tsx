import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { http, HttpResponse } from 'msw'
import { server } from '../mocks/server'
import SalesPerformance from '../../../src/pages/SalesPerformance'

// The page reads businessId/staffId from AuthContext; the tabs themselves take
// plain props, so a minimal auth stand-in is enough to drive the real fetch.
vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: { id: 'staff-1', business_id: 'biz-1', role: 'owner' } }),
}))

vi.mock('../../../src/components/Toast', () => ({
  useToast: () => ({ showToast: vi.fn() }),
}))

/**
 * Integration test for the §7/§8 state contract on a CORE_PRODUCT surface.
 *
 * This deliberately fails the network call rather than mocking supabase-js.
 * The original defect was that the loader destructured only `{ data }`, so an
 * HTTP error produced `data === null`, the component set an empty array, and
 * the user saw a silently-empty page. Driving a real error response through
 * MSW proves the error path is wired end to end — which is exactly what a
 * text-marker audit cannot establish.
 */
describe('SalesPerformance — error state contract', () => {
  beforeEach(() => {
    // Match any host: the Supabase base URL comes from VITE_SUPABASE_URL, and
    // the test must not depend on whatever happens to be in .env.
    server.use(
      http.get(/\/rest\/v1\/sales_targets/, () =>
        HttpResponse.json({ message: 'relation does not exist' }, { status: 404 }),
      ),
    )
  })

  it('renders an announced error state instead of a silently-empty targets page', async () => {
    render(<SalesPerformance />)

    const alert = await screen.findByRole('alert', {}, { timeout: 5000 })
    expect(alert).toHaveTextContent(/sales targets unavailable/i)
    expect(alert).toHaveTextContent(/could not load your sales targets/i)
  })

  it('offers a recoverable retry rather than a terminal dead end (§8)', async () => {
    render(<SalesPerformance />)

    const retry = await screen.findByRole('button', { name: /try again/i }, { timeout: 5000 })
    expect(retry).toBeEnabled()

    // Clicking retry re-issues the request; the failure persists here, so the
    // state must remain an error state rather than flashing empty content.
    await userEvent.click(retry)
    await waitFor(() => {
      expect(screen.getByRole('alert')).toBeInTheDocument()
    })
  })

  it('does not surface database internals to the user (§14)', async () => {
    const { container } = render(<SalesPerformance />)

    const alert = await screen.findByRole('alert', {}, { timeout: 5000 })
    const visible = (container.textContent || '').toLowerCase()
    expect(alert).toBeInTheDocument()
    for (const leak of ['relation does not exist', 'postgrest', 'pgrst', 'rpc']) {
      expect(visible).not.toContain(leak)
    }
  })
})
