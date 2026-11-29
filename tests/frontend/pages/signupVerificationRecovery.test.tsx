import { describe, expect, it, vi, beforeEach, afterEach } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

const mocks = vi.hoisted(() => ({
  signUp: vi.fn(),
  resend: vi.fn(),
  signInWithOAuth: vi.fn(),
  navigate: vi.fn(),
  membership: 'anonymous' as string,
  session: null as { user: { id: string } } | null,
  refreshStaff: vi.fn(),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    auth: {
      signUp: (...args: unknown[]) => mocks.signUp(...args),
      resend: (...args: unknown[]) => mocks.resend(...args),
      signInWithOAuth: (...args: unknown[]) => mocks.signInWithOAuth(...args),
    },
    rpc: vi.fn(async () => ({ data: null, error: null })),
    from: vi.fn(() => ({ insert: vi.fn(async () => ({ error: null })) })),
  },
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({
    session: mocks.session,
    membership: mocks.membership,
    refreshStaff: mocks.refreshStaff,
  }),
}))

vi.mock('../../../src/lib/LocaleContext', () => ({
  useLocale: () => ({ translations: {} }),
}))

vi.mock('../../../src/lib/metaPixel', () => ({ trackPageView: vi.fn(), trackLead: vi.fn() }))
vi.mock('../../../src/lib/ga4', () => ({ trackSignupStarted: vi.fn(), trackSignUp: vi.fn(), trackLogin: vi.fn(), trackBusinessCreated: vi.fn(), trackOnboardingComplete: vi.fn() }))
vi.mock('../../../src/lib/attribution', () => ({ captureAttribution: vi.fn(), getStoredAttribution: vi.fn(() => null), clearStoredAttribution: vi.fn() }))

vi.mock('react-router-dom', async () => {
  const actual = await vi.importActual<typeof import('react-router-dom')>('react-router-dom')
  return { ...actual, useNavigate: () => mocks.navigate }
})

import Signup from '../../../src/pages/Signup'

const PENDING_KEY = 'avenize_pending_verification'

function renderSignup() {
  return render(
    <MemoryRouter>
      <Signup />
    </MemoryRouter>,
  )
}

/** The form sits behind the entry choice; click through it first. */
function openWorkspaceForm() {
  fireEvent.click(screen.getByRole('button', { name: /Set up a workspace/ }))
}

/** Fill the workspace form and submit it. */
function submitSignup() {
  openWorkspaceForm()
  fireEvent.change(screen.getByPlaceholderText('Acme Nigeria Ltd'), { target: { value: 'Ada Works' } })
  fireEvent.change(screen.getByPlaceholderText('Chinedu Okonkwo'), { target: { value: 'Ada Lovelace' } })
  fireEvent.change(screen.getByPlaceholderText('you@company.com'), { target: { value: 'ada@example.com' } })
  fireEvent.change(screen.getByPlaceholderText('Min. 8 characters'), { target: { value: 'correct-horse' } })
  fireEvent.change(screen.getByPlaceholderText('Re-enter your password'), { target: { value: 'correct-horse' } })
  fireEvent.click(screen.getByRole('button', { name: /Create my workspace/ }))
}

describe('Signup verification recovery', () => {
  beforeEach(() => {
    window.sessionStorage.clear()
    window.localStorage.clear()
    mocks.membership = 'anonymous'
    mocks.session = null
    mocks.signUp.mockReset()
    mocks.resend.mockReset()
    mocks.navigate.mockReset()
    mocks.refreshStaff.mockReset()
    vi.clearAllMocks()
  })

  afterEach(() => {
    window.sessionStorage.clear()
  })

  it('records only the address and workspace name when confirmation is pending', async () => {
    mocks.signUp.mockResolvedValue({ data: { session: null, user: { id: 'u1' } }, error: null })
    renderSignup()

    submitSignup()

    await waitFor(() => expect(screen.getByText('Check your email')).toBeTruthy())
    const raw = window.sessionStorage.getItem(PENDING_KEY) ?? ''
    expect(raw).toContain('ada@example.com')
    expect(raw).not.toMatch(/correct-horse|password|token/i)
  })

  it('restores the explanation after a refresh instead of showing an empty form', async () => {
    window.sessionStorage.setItem(
      PENDING_KEY,
      JSON.stringify({ v: 1, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: Date.now() }),
    )

    renderSignup()

    expect(screen.getByText('Check your email')).toBeTruthy()
    expect(screen.getByText('ada@example.com')).toBeTruthy()
    expect(screen.getByText(/Ada Works/)).toBeTruthy()
  })

  it('does not treat the client-side record as proof of confirmation', () => {
    window.sessionStorage.setItem(
      PENDING_KEY,
      JSON.stringify({ v: 1, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: Date.now() }),
    )

    renderSignup()

    expect(screen.getByText(/not finished until you open that link/i)).toBeTruthy()
    expect(mocks.navigate).not.toHaveBeenCalled()
  })

  it('routes by the session once verification happens in another tab', async () => {
    window.sessionStorage.setItem(
      PENDING_KEY,
      JSON.stringify({ v: 1, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: Date.now() }),
    )
    mocks.membership = 'member'
    mocks.session = { user: { id: 'u1' } }

    renderSignup()

    await waitFor(() => expect(mocks.navigate).toHaveBeenCalled())
    expect(mocks.navigate.mock.calls[0][0]).toBe('/app')
    expect(window.sessionStorage.getItem(PENDING_KEY)).toBeNull()
  })

  it('sends the user to onboarding when the session resolves to onboarding_required', async () => {
    window.sessionStorage.setItem(
      PENDING_KEY,
      JSON.stringify({ v: 1, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: Date.now() }),
    )
    mocks.membership = 'onboarding_required'
    mocks.session = { user: { id: 'u1' } }

    renderSignup()

    await waitFor(() => expect(mocks.navigate).toHaveBeenCalledWith('/onboarding', { replace: true }))
  })

  it('shows a visible confirmation when the resend succeeds', async () => {
    window.sessionStorage.setItem(
      PENDING_KEY,
      JSON.stringify({ v: 1, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: Date.now() }),
    )
    mocks.resend.mockResolvedValue({ error: null })
    renderSignup()

    fireEvent.click(screen.getByRole('button', { name: /Resend confirmation email/ }))

    await waitFor(() => expect(screen.getByText(/sent again/i)).toBeTruthy())
    expect(mocks.resend).toHaveBeenCalledTimes(1)
  })

  it('surfaces a failed resend instead of doing nothing silently', async () => {
    window.sessionStorage.setItem(
      PENDING_KEY,
      JSON.stringify({ v: 1, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: Date.now() }),
    )
    mocks.resend.mockResolvedValue({ error: new Error('rate limited') })
    renderSignup()

    fireEvent.click(screen.getByRole('button', { name: /Resend confirmation email/ }))

    await waitFor(() => expect(screen.getByRole('alert')).toBeTruthy())
    expect(screen.getByRole('alert').textContent).toMatch(/could not resend/i)
  })

  it('issues exactly one resend under a double click', async () => {
    window.sessionStorage.setItem(
      PENDING_KEY,
      JSON.stringify({ v: 1, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: Date.now() }),
    )
    let release: (value: unknown) => void = () => {}
    mocks.resend.mockImplementation(() => new Promise((resolve) => { release = resolve }))
    renderSignup()

    const button = screen.getByRole('button', { name: /Resend confirmation email/ })
    fireEvent.click(button)
    fireEvent.click(button)
    await waitFor(() => expect(mocks.resend).toHaveBeenCalledTimes(1))

    release({ error: null })
    await waitFor(() => expect(screen.getByText(/sent again/i)).toBeTruthy())
    expect(mocks.resend).toHaveBeenCalledTimes(1)
  })

  it('clears the record when the visitor chooses a different email', async () => {
    window.sessionStorage.setItem(
      PENDING_KEY,
      JSON.stringify({ v: 1, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: Date.now() }),
    )
    renderSignup()

    fireEvent.click(screen.getByRole('button', { name: /Use a different email/ }))

    expect(window.sessionStorage.getItem(PENDING_KEY)).toBeNull()
    openWorkspaceForm()
    await waitFor(() => expect(screen.getByRole('button', { name: /Create my workspace/ })).toBeTruthy())
  })

  it('clears the record once a session is issued at signup time', async () => {
    mocks.signUp.mockResolvedValue({ data: { session: { user: { id: 'u1' } }, user: { id: 'u1' } }, error: null })
    mocks.refreshStaff.mockResolvedValue({ business_id: 'b1' })
    renderSignup()

    submitSignup()

    await waitFor(() => expect(mocks.signUp).toHaveBeenCalled())
    expect(window.sessionStorage.getItem(PENDING_KEY)).toBeNull()
  })

  it('routes an already-verified member rather than showing the pending screen', async () => {
    mocks.membership = 'member'
    mocks.session = { user: { id: 'u1' } }
    mocks.signUp.mockResolvedValue({ data: { session: { user: { id: 'u1' } }, user: { id: 'u1' } }, error: null })
    mocks.refreshStaff.mockResolvedValue({ business_id: 'b1' })
    renderSignup()

    submitSignup()

    await waitFor(() => expect(mocks.navigate).toHaveBeenCalled())
    expect(mocks.navigate.mock.calls[0][0]).toBe('/app')
    expect(window.sessionStorage.getItem(PENDING_KEY)).toBeNull()
  })
}, 20_000)
