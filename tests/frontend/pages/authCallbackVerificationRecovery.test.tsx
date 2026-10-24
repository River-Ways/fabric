import { describe, expect, it, vi, beforeEach, afterEach } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

const mocks = vi.hoisted(() => ({
  exchangeCodeForSession: vi.fn(),
  getSession: vi.fn(),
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

const PENDING_KEY = 'avenize_pending_verification'

function seedPending() {
  window.sessionStorage.setItem(
    PENDING_KEY,
    JSON.stringify({ v: 1, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: Date.now() }),
  )
}

describe('AuthCallback verification completion', () => {
  beforeEach(() => {
    window.sessionStorage.clear()
    window.history.replaceState({}, '', '/auth/callback')
    mocks.exchangeCodeForSession.mockReset()
    mocks.getSession.mockReset()
    mocks.navigate.mockReset()
    mocks.membership = 'anonymous'
  })

  afterEach(() => {
    window.sessionStorage.clear()
  })

  it('retires the recovery record when the emailed link yields a session', async () => {
    seedPending()
    mocks.membership = 'member'
    mocks.exchangeCodeForSession.mockResolvedValue({
      data: { session: { user: { id: 'u1', user_metadata: {} } } },
      error: null,
    })

    render(
      <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
        <AuthCallback />
      </MemoryRouter>,
    )

    await waitFor(() => expect(window.sessionStorage.getItem(PENDING_KEY)).toBeNull())
  })

  it('keeps the record when the exchange fails, so the visitor can still recover', async () => {
    seedPending()
    mocks.exchangeCodeForSession.mockResolvedValue({
      data: { session: null },
      error: new Error('invalid request'),
    })

    render(
      <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
        <AuthCallback />
      </MemoryRouter>,
    )

    await waitFor(() => expect(screen.getByText('Something went wrong')).toBeTruthy())
    expect(window.sessionStorage.getItem(PENDING_KEY)).not.toBeNull()
  })

  it('keeps the record when the confirmation link has expired', async () => {
    seedPending()
    mocks.exchangeCodeForSession.mockResolvedValue({ data: { session: null }, error: null })

    render(
      <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
        <AuthCallback />
      </MemoryRouter>,
    )

    await waitFor(() => expect(screen.getByText(/expired or was already used/i)).toBeTruthy())
    expect(window.sessionStorage.getItem(PENDING_KEY)).not.toBeNull()
  })
}, 20_000)
