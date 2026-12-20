import { beforeEach, describe, expect, it, vi } from 'vitest'
import { fireEvent, render, screen, within } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import FeaturesDirectory from '../../../src/pages/FeaturesDirectory'

// The page composes four workspace hooks. They are stubbed so the directory's
// own rendering and access mapping run for real against the real catalogue.
const state = vi.hoisted(() => ({
  modules: new Set<string>(),
  loading: false,
  resolved: true,
  register: vi.fn(),
  interest: {
    registered: new Set<string>(),
    available: true as boolean | null,
    pending: false,
    error: null as string | null,
    register: vi.fn(),
  },
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: { id: 'staff-1', business_id: 'biz-1', role: 'owner', name: 'Owner' } }),
}))
vi.mock('../../../src/lib/BusinessContext', () => ({
  useActiveBusinessId: () => 'biz-1',
}))
vi.mock('../../../src/lib/useExperienceContext', () => ({
  useExperienceContext: () => ({ isPrivileged: true, isToolAuthorized: () => true }),
}))
vi.mock('../../../src/lib/useModuleAccess', () => ({
  useAccessibleModules: () => ({
    modules: state.modules,
    loading: state.loading,
    resolved: state.resolved,
  }),
}))
vi.mock('../../../src/lib/featureInterest', () => ({
  useFeatureInterest: () => state.interest,
}))

function renderDirectory() {
  return render(
    <MemoryRouter>
      <FeaturesDirectory />
    </MemoryRouter>,
  )
}

function card(container: HTMLElement, key: string) {
  const element = container.querySelector<HTMLElement>(`[data-feature-key="${key}"]`)
  if (!element) throw new Error(`card ${key} not rendered`)
  return element
}

beforeEach(() => {
  state.modules = new Set(['crm', 'finance', 'people'])
  state.loading = false
  state.resolved = true
  state.register = vi.fn()
  state.interest = {
    registered: new Set<string>(),
    available: true,
    pending: false,
    error: null,
    register: state.register,
  }
})

describe('FeaturesDirectory', () => {
  it('opens on the released layer and does not show unreleased features', () => {
    const { container } = renderDirectory()

    expect(screen.getByRole('heading', { name: 'Everything your business needs. One place.' })).toBeTruthy()
    expect(card(container, 'crm')).toBeTruthy()
    expect(container.querySelector('[data-feature-key="business-graph"]')).toBeNull()
    expect(container.querySelector('[data-feature-key="sponsored-demand"]')).toBeNull()
  })

  it('shows coming features as unavailable, with interest instead of a route', () => {
    const { container } = renderDirectory()

    fireEvent.click(screen.getByRole('tab', { name: /Coming/ }))

    const coming = card(container, 'business-graph')
    expect(coming.getAttribute('data-feature-access')).toBe('coming')
    expect(coming.querySelector('a[href^="/app"]')).toBeNull()
    expect(within(coming).getByText('Planned')).toBeTruthy()
  })

  it('shows the ecosystem with its boundaries and without interest buttons', () => {
    const { container } = renderDirectory()

    fireEvent.click(screen.getByRole('tab', { name: /Ecosystem/ }))

    expect(screen.getByRole('heading', { name: 'Before you explore the ecosystem' })).toBeTruthy()
    const ecosystem = card(container, 'sponsored-demand')
    expect(within(ecosystem).queryByRole('button', { name: /interested/i })).toBeNull()
  })

  it('maps a missing module to "not enabled" only once the answer is known', () => {
    state.modules = new Set()
    const { container, unmount } = renderDirectory()
    expect(card(container, 'crm').getAttribute('data-feature-access')).toBe('not_enabled')
    unmount()

    state.resolved = false
    const second = renderDirectory()
    expect(card(second.container, 'crm').getAttribute('data-feature-access')).toBe('open')
  })

  it('records interest against the feature key', () => {
    const { container } = renderDirectory()
    fireEvent.click(screen.getByRole('tab', { name: /Coming/ }))

    fireEvent.click(within(card(container, 'business-graph')).getByRole('button', { name: /interested/i }))
    expect(state.register).toHaveBeenCalledWith('business-graph')
  })

  it('says interest registration is unavailable instead of offering a dead button', () => {
    state.interest.available = false
    const { container } = renderDirectory()
    fireEvent.click(screen.getByRole('tab', { name: /Coming/ }))

    const coming = card(container, 'business-graph')
    expect(within(coming).getByText('Interest registration unavailable')).toBeTruthy()
    expect(within(coming).queryByRole('button', { name: /interested/i })).toBeNull()
  })

  it('filters by search and explains an empty result', () => {
    const { container } = renderDirectory()

    fireEvent.change(screen.getByRole('searchbox', { name: /Search features/i }), {
      target: { value: 'invoic' },
    })
    expect(container.querySelector('[data-feature-key="crm"]')).toBeNull()

    fireEvent.change(screen.getByRole('searchbox', { name: /Search features/i }), {
      target: { value: 'zzzz' },
    })
    expect(screen.getByText(/No features match/)).toBeTruthy()
  })
})
