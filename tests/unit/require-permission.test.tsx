import { render, screen } from '@testing-library/react'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import RequirePermission from '../../src/components/RequirePermission'

const authState = vi.hoisted(() => ({
  staff: { id: 'member-1', business_id: 'workspace-1', role: 'owner', active: true },
  membership: 'member',
  loading: false,
}))

vi.mock('../../src/lib/AuthContext', () => ({
  useAuth: () => authState,
}))

function renderGate(module: 'settings' | 'staff' | 'analytics' = 'settings', permission: 'edit' | 'view' | 'export' = 'edit') {
  return render(
    <RequirePermission module={module} permission={permission}>
      <div>Protected settings content</div>
    </RequirePermission>,
  )
}

describe('RequirePermission', () => {
  beforeEach(() => {
    authState.staff = { id: 'member-1', business_id: 'workspace-1', role: 'owner', active: true }
    authState.membership = 'member'
    authState.loading = false
  })

  it('allows a workspace owner to edit settings', () => {
    renderGate()
    expect(screen.getByText('Protected settings content')).toBeInTheDocument()
  })

  it('allows an administrator when the core permission matrix grants edit', () => {
    authState.staff = { ...authState.staff, role: 'admin' }
    renderGate()
    expect(screen.getByText('Protected settings content')).toBeInTheDocument()
  })

  it('denies a manager who can view but cannot edit settings', () => {
    authState.staff = { ...authState.staff, role: 'manager' }
    renderGate()
    expect(screen.queryByText('Protected settings content')).not.toBeInTheDocument()
    expect(screen.getByRole('alert')).toHaveTextContent(/don't have permission/i)
  })

  it('fails closed for inactive or unresolved membership', () => {
    authState.staff = { ...authState.staff, active: false }
    renderGate()
    expect(screen.queryByText('Protected settings content')).not.toBeInTheDocument()
  })

  it('allows a manager to view staff information but not edit workspace settings', () => {
    authState.staff = { ...authState.staff, role: 'manager' }
    const view = renderGate('staff', 'view')
    expect(screen.getByText('Protected settings content')).toBeInTheDocument()
    view.unmount()

    renderGate('settings', 'edit')
    expect(screen.queryByText('Protected settings content')).not.toBeInTheDocument()
  })

  it('allows an administrator to export analytics but denies that capability to a team lead', () => {
    authState.staff = { ...authState.staff, role: 'admin' }
    const view = renderGate('analytics', 'export')
    expect(screen.getByText('Protected settings content')).toBeInTheDocument()
    view.unmount()

    authState.staff = { ...authState.staff, role: 'team_lead' }
    renderGate('analytics', 'export')
    expect(screen.queryByText('Protected settings content')).not.toBeInTheDocument()
  })
})
