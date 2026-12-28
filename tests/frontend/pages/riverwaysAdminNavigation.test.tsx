import { describe, expect, it, vi } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { MemoryRouter, Route, Routes, useLocation, useNavigate } from 'react-router-dom'
import RiverwaysAdmin from '../../../src/pages/RiverwaysAdmin'

vi.mock('../../../src/lib/riverwaysAdmin', () => ({
  isRiverwaysAdmin: vi.fn(async () => true),
  getRiverwaysAdminOverview: vi.fn(async () => ({ dependencies: { total: 1, healthy: 1 } })),
}))

vi.mock('../../../src/lib/riverwaysActivity', () => ({
  globalSearch: vi.fn(async () => ({ users: [], organizations: [], events: [], incidents: [], rpcs: [] })),
}))

vi.mock('../../../src/components/riverways/ActivityPanels', () => ({
  ActivityPanel: () => <div>Live Activity surface</div>,
  UsersPanel: () => <div>Users surface</div>,
  OrgsPanel: () => <div>Organizations surface</div>,
  AiPanel: () => <div>AI Activity surface</div>,
  BillingPanel: () => <div>Billing surface</div>,
  SecurityPanel: () => <div>Security surface</div>,
  ErrorsPanel: () => <div>Errors surface</div>,
  HealingPanel: () => <div>Self-Healing surface</div>,
  AnalyticsPanel: () => <div>Analytics surface</div>,
}))

vi.mock('../../../src/pages/RiverwaysAdminAccounts', () => ({
  default: () => <div>Accounts surface</div>,
}))
vi.mock('../../../src/components/riverways/PaymentInvestigationPanel', () => ({
  default: () => <div>Payments surface</div>,
}))
vi.mock('../../../src/components/riverways/SystemGovernanceSection', () => ({
  default: () => <div>System Governance surface</div>,
}))
vi.mock('../../../src/pages/PlatformOpsDashboard', () => ({
  default: () => <div>Platform Operations surface</div>,
}))
vi.mock('../../../src/pages/BuilderDashboard', () => ({
  default: () => <div>Product Insights surface</div>,
}))

function RouterProbe() {
  const location = useLocation()
  const navigate = useNavigate()
  return (
    <>
      <output data-testid="location">{location.pathname}{location.search}</output>
      <button onClick={() => navigate(-1)}>Back in history</button>
    </>
  )
}

describe('River Ways unified administration navigation', () => {
  it('opens legacy deep links, persists tab selection, and supports browser history', async () => {
    const user = userEvent.setup()
    render(
      <MemoryRouter initialEntries={['/riverways-admin?view=builder']}>
        <RouterProbe />
        <Routes>
          <Route path="/riverways-admin" element={<RiverwaysAdmin />} />
        </Routes>
      </MemoryRouter>,
    )

    expect(await screen.findByText('Product Insights surface')).toBeTruthy()

    await user.click(screen.getByRole('button', { name: 'Accounts' }))
    expect(await screen.findByText('Accounts surface')).toBeTruthy()
    await waitFor(() => expect(screen.getByTestId('location').textContent).toContain('tab=accounts'))

    await user.click(screen.getByRole('button', { name: 'Users' }))
    expect(await screen.findByText('Users surface')).toBeTruthy()
    await waitFor(() => expect(screen.getByTestId('location').textContent).toContain('tab=users'))

    await user.click(screen.getByRole('button', { name: 'Back in history' }))
    expect(await screen.findByText('Accounts surface')).toBeTruthy()
    await waitFor(() => expect(screen.getByTestId('location').textContent).toContain('tab=accounts'))

    await user.click(screen.getByRole('button', { name: 'governance' }))
    expect(await screen.findByText('System Governance surface')).toBeTruthy()
    await waitFor(() => expect(screen.getByTestId('location').textContent).toContain('section=governance'))
  })
})
