import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { describe, expect, it, vi } from 'vitest'

const { rpc } = vi.hoisted(() => ({ rpc: vi.fn() }))

vi.mock('../../../src/lib/supabase', () => ({ supabase: { rpc } }))
vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ membership: 'onboarding_required', refreshStaff: vi.fn() }),
}))

import OnboardingGate from '../../../src/components/OnboardingGate'

const renderGate = () =>
  render(
    <MemoryRouter initialEntries={['/onboarding']}>
      <Routes>
        <Route path="/onboarding" element={<OnboardingGate><div>wizard</div></OnboardingGate>} />
        <Route path="/app" element={<div>app-home</div>} />
        <Route path="/login" element={<div>login-page</div>} />
      </Routes>
    </MemoryRouter>,
  )

describe('OnboardingGate behaviour', () => {
  it('renders the wizard for a new account with no identity', async () => {
    rpc.mockImplementation(() => Promise.resolve({ data: [], error: null }))
    renderGate()
    await waitFor(() => expect(screen.getByText('wizard')).toBeTruthy())
  })

  it('does not render the wizard for an account that already has a business', async () => {
    rpc.mockImplementation(() => Promise.resolve({ data: [{ staff_id: 's1', business_id: 'b1' }], error: null }))
    renderGate()
    await waitFor(() => expect(screen.getByText('app-home')).toBeTruthy())
    expect(screen.queryByText('wizard')).toBeNull()
  })

  it('settles into a recoverable error when the identity request rejects', async () => {
    rpc.mockImplementation(() => Promise.reject(new Error('network down')))
    renderGate()
    await waitFor(() => expect(screen.getByText(/couldn't verify your account/i)).toBeTruthy())
    expect(screen.queryByText(/Restoring your workspace/i)).toBeNull()
    expect(screen.queryByText('wizard')).toBeNull()
  })

  it('re-runs the identity lookup when the visitor retries', async () => {
    rpc.mockImplementation(() => Promise.reject(new Error('network down')))
    renderGate()
    const retry = await screen.findByRole('button', { name: /retry/i })
    const before = rpc.mock.calls.length
    fireEvent.click(retry)
    await waitFor(() => expect(rpc.mock.calls.length).toBeGreaterThan(before))
  })
})
