import { describe, expect, it, vi, beforeEach } from 'vitest'
import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

const mocks = vi.hoisted(() => ({
  metadata: {} as Record<string, unknown>,
  navigate: vi.fn(),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: { rpc: vi.fn(async () => ({ data: null, error: null })), auth: { signOut: vi.fn() } },
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({
    session: { user: { id: 'u1', user_metadata: mocks.metadata } },
    refreshStaff: vi.fn(),
    signOut: vi.fn(),
  }),
}))

vi.mock('../../../src/lib/onboarding', () => ({ createBusinessAndOwner: vi.fn() }))
vi.mock('../../../src/lib/useUsageTracking', () => ({ logUsageEvent: vi.fn() }))
vi.mock('../../../src/lib/riverwaysActivity', () => ({ logPlatformActivity: vi.fn() }))
vi.mock('../../../src/lib/businessOS', () => ({ recordDiscoveryReferral: vi.fn() }))

vi.mock('react-router-dom', async () => {
  const actual = await vi.importActual<typeof import('react-router-dom')>('react-router-dom')
  return { ...actual, useNavigate: () => mocks.navigate }
})

import Onboarding from '../../../src/pages/Onboarding'

function businessNameInput(): HTMLInputElement {
  return screen.getByPlaceholderText('Your Company Ltd') as HTMLInputElement
}

describe('Onboarding signup handoff', () => {
  beforeEach(() => {
    window.localStorage.clear()
    mocks.metadata = {}
    mocks.navigate.mockReset()
  })

  it('prefills the workspace name from signup metadata', () => {
    mocks.metadata = { business_name: 'Ada Works' }

    render(
      <MemoryRouter initialEntries={['/onboarding']}>
        <Onboarding />
      </MemoryRouter>,
    )

    expect(businessNameInput().value).toBe('Ada Works')
  })

  it('trims the metadata value so the field is not seeded with padding', () => {
    mocks.metadata = { business_name: '  Ada Works  ' }

    render(
      <MemoryRouter initialEntries={['/onboarding']}>
        <Onboarding />
      </MemoryRouter>,
    )

    expect(businessNameInput().value).toBe('Ada Works')
  })

  it('starts blank when the signup carried no workspace name', () => {
    mocks.metadata = {}

    render(
      <MemoryRouter initialEntries={['/onboarding']}>
        <Onboarding />
      </MemoryRouter>,
    )

    expect(businessNameInput().value).toBe('')
  })

  it('does not invent a name from an unrelated metadata key', () => {
    mocks.metadata = { full_name: 'Ada Lovelace' }

    render(
      <MemoryRouter initialEntries={['/onboarding']}>
        <Onboarding />
      </MemoryRouter>,
    )

    expect(businessNameInput().value).toBe('')
  })
})
