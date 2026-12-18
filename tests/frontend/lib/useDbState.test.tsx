import { describe, it, expect } from 'vitest'
import { render, screen } from '@testing-library/react'
import { DbStateBanner, classifyDbState } from '../../../src/lib/useDbState'

describe('DbStateBanner', () => {
  it('renders nothing when configured', () => {
    const { container } = render(<DbStateBanner state="configured" />)
    expect(container.firstChild).toBeNull()
  })

  it('renders nothing while checking', () => {
    const { container } = render(<DbStateBanner state="checking" />)
    expect(container.firstChild).toBeNull()
  })

  it('shows an actionable migration message when migrations are missing', () => {
    render(<DbStateBanner state="migrations-missing" />)
    expect(screen.getByText(/supabase db push/i)).toBeInTheDocument()
    expect(screen.getByText(/058/)).toBeInTheDocument()
  })

  it('shows an offline message when the DB is unreachable', () => {
    render(<DbStateBanner state="offline" />)
    expect(screen.getByText(/Cannot reach the database/i)).toBeInTheDocument()
  })

  it('names the missing build variables when the build is unconfigured', () => {
    render(<DbStateBanner state="not-configured" />)
    expect(screen.getByText(/VITE_SUPABASE_URL/)).toBeInTheDocument()
    expect(screen.getByText(/VITE_SUPABASE_ANON_KEY/)).toBeInTheDocument()
    expect(screen.getByText(/Retrying will not help/i)).toBeInTheDocument()
  })

  it('does not blame the network when the build is unconfigured', () => {
    render(<DbStateBanner state="not-configured" />)
    expect(screen.queryByText(/Cannot reach the database/i)).toBeNull()
  })
})

describe('classifyDbState', () => {
  it('reports not-configured even when an error is present (config wins)', () => {
    expect(classifyDbState(false, { message: 'network error' })).toBe('not-configured')
    expect(classifyDbState(false, null)).toBe('not-configured')
  })

  it('reports configured for a healthy probe', () => {
    expect(classifyDbState(true, null)).toBe('configured')
  })

  it('reports migrations-missing for PGRST205 and relation errors', () => {
    expect(classifyDbState(true, { code: 'PGRST205' })).toBe('migrations-missing')
    expect(classifyDbState(true, { message: 'relation "business_events" does not exist' })).toBe('migrations-missing')
  })

  it('reports offline only for a network failure', () => {
    expect(classifyDbState(true, { message: 'TypeError: Failed to fetch: network error' })).toBe('offline')
  })

  it('does not claim a network failure for an authorization error', () => {
    expect(classifyDbState(true, { code: '42501', message: 'permission denied' })).toBe('configured')
  })
})
