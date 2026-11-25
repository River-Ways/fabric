import { describe, expect, it, vi, beforeEach, afterEach } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

const mocks = vi.hoisted(() => ({
  exchangeCodeForSession: vi.fn(),
  getSession: vi.fn(),
  rpc: vi.fn(),
  navigate: vi.fn(),
  membership: 'anonymous' as string,
  refreshStaff: vi.fn(),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    auth: {
      exchangeCodeForSession: (...a: unknown[]) => mocks.exchangeCodeForSession(...a),
      getSession: (...a: unknown[]) => mocks.getSession(...a),
      updateUser: vi.fn(async () => ({ error: null })),
    },
    rpc: (...a: unknown[]) => mocks.rpc(...a),
  },
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ session: null, membership: mocks.membership, refreshStaff: mocks.refreshStaff }),
}))

vi.mock('../../../src/lib/mfa', () => ({
  getUserMfa: vi.fn(async () => ({ required: false, verified: false })),
  mfaRequired: () => false,
  isMfaVerified: () => true,
}))

vi.mock('../../../src/lib/ga4', () => ({ trackLogin: vi.fn(), trackSignUp: vi.fn() }))

vi.mock('react-router-dom', async () => {
  const actual = await vi.importActual<typeof import('react-router-dom')>('react-router-dom')
  return { ...actual, useNavigate: () => mocks.navigate }
})

import AuthCallback from '../../../src/pages/AuthCallback'

const INVITE_KEY = 'avenize_pending_invite'

function seedInvite(token = 'tok_abcdefghijklmnopqrstuvwxyz012345') {
  window.localStorage.setItem(
    INVITE_KEY,
    JSON.stringify({ v: 2, token, businessName: 'Ada Works', role: 'staff', recordedAt: Date.now() }),
  )
}

function signedInSession() {
  return {
    data: { session: { user: { id: 'u1', email: 'invitee@example.com', user_metadata: {} } } },
    error: null,
  }
}

describe('AuthCallback pending invite acceptance', () => {
  beforeEach(() => {
    window.localStorage.clear()
    window.sessionStorage.clear()
    window.history.replaceState({}, '', '/auth/callback')
    mocks.exchangeCodeForSession.mockReset()
    mocks.getSession.mockReset()
    mocks.rpc.mockReset()
    mocks.navigate.mockReset()
    mocks.refreshStaff.mockReset()
    mocks.membership = 'anonymous'
    mocks.rpc.mockResolvedValue({ data: null, error: null })
  })

  afterEach(() => {
    window.localStorage.clear()
    window.sessionStorage.clear()
  })

  it('accepts the parked invite once the emailed link yields a session', async () => {
    seedInvite()
    mocks.membership = 'onboarding_required'
    mocks.exchangeCodeForSession.mockResolvedValue(signedInSession())

    render(
      <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
        <AuthCallback />
      </MemoryRouter>,
    )

    await waitFor(() => expect(mocks.rpc).toHaveBeenCalledWith('accept_invite', {
      p_token: 'tok_abcdefghijklmnopqrstuvwxyz012345',
      p_staff_name: null,
    }))
    // The record retires only after the server accepted it.
    await waitFor(() => expect(window.localStorage.getItem(INVITE_KEY)).toBeNull())
  })

  it('does not touch accept_invite when no invite was parked', async () => {
    mocks.membership = 'onboarding_required'
    mocks.exchangeCodeForSession.mockResolvedValue(signedInSession())

    render(
      <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
        <AuthCallback />
      </MemoryRouter>,
    )

    await waitFor(() => expect(mocks.navigate).toHaveBeenCalled())
    expect(mocks.rpc).not.toHaveBeenCalled()
  })

  it('never calls accept_invite for an existing member, even if a record lingers', async () => {
    seedInvite()
    mocks.membership = 'member'
    mocks.exchangeCodeForSession.mockResolvedValue(signedInSession())

    render(
      <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
        <AuthCallback />
      </MemoryRouter>,
    )

    await waitFor(() => expect(mocks.navigate).toHaveBeenCalled())
    expect(mocks.rpc).not.toHaveBeenCalled()
  })

  it('retires a spent invite instead of stranding the teammate on an error', async () => {
    seedInvite()
    mocks.membership = 'onboarding_required'
    mocks.exchangeCodeForSession.mockResolvedValue(signedInSession())
    mocks.rpc.mockResolvedValue({ data: null, error: { message: 'Already a member of this business' } })

    render(
      <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
        <AuthCallback />
      </MemoryRouter>,
    )

    await waitFor(() => expect(window.localStorage.getItem(INVITE_KEY)).toBeNull())
    expect(screen.queryByText('Something went wrong')).toBeNull()
  })

  it('surfaces a genuine rejection without silently discarding the invite', async () => {
    seedInvite()
    mocks.membership = 'onboarding_required'
    mocks.exchangeCodeForSession.mockResolvedValue(signedInSession())
    mocks.rpc.mockResolvedValue({
      data: null,
      error: { message: 'Email mismatch - use the invited email address' },
    })

    render(
      <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
        <AuthCallback />
      </MemoryRouter>,
    )

    await waitFor(() => expect(screen.getByText(/Email mismatch/i)).toBeTruthy())
    // A mismatch is not retryable by us, but the record is the only pointer the
    // teammate has; leave the decision to a fresh invitation rather than guessing.
    expect(window.localStorage.getItem(INVITE_KEY)).not.toBeNull()
  })

  it('ignores a foreign-version invite record rather than sending it to the server', async () => {
    window.localStorage.setItem(
      INVITE_KEY,
      JSON.stringify({ v: 1, token: 'tok_stale', recordedAt: Date.now() }),
    )
    mocks.membership = 'onboarding_required'
    mocks.exchangeCodeForSession.mockResolvedValue(signedInSession())

    render(
      <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
        <AuthCallback />
      </MemoryRouter>,
    )

    await waitFor(() => expect(mocks.navigate).toHaveBeenCalled())
    expect(mocks.rpc).not.toHaveBeenCalled()
  })
}, 20_000)
