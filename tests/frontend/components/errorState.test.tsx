import { describe, it, expect, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import ErrorState from '../../../src/components/ErrorState'

/**
 * Contract tests for the canonical ErrorState primitive (§5, §7, §8, §14).
 *
 * These lock the behaviours that make an error state trustworthy:
 *  - it is announced to assistive tech (role=alert);
 *  - the retry affordance makes the state recoverable rather than terminal;
 *  - copy stays in business language and never leaks transport/db internals.
 */
describe('ErrorState', () => {
  it('announces itself to assistive technology', () => {
    render(<ErrorState />)
    expect(screen.getByRole('alert')).toBeInTheDocument()
  })

  it('renders the supplied title and description', () => {
    render(<ErrorState title="Sales targets unavailable" description="We could not load your sales targets." />)
    expect(screen.getByText('Sales targets unavailable')).toBeInTheDocument()
    expect(screen.getByText('We could not load your sales targets.')).toBeInTheDocument()
  })

  it('omits the retry affordance when no handler is given, so it never renders a dead button', () => {
    render(<ErrorState />)
    expect(screen.queryByRole('button')).not.toBeInTheDocument()
  })

  it('renders a working retry that invokes the handler exactly once', async () => {
    const onRetry = vi.fn()
    render(<ErrorState onRetry={onRetry} />)

    const retry = screen.getByRole('button', { name: /try again/i })
    await userEvent.click(retry)

    expect(onRetry).toHaveBeenCalledTimes(1)
  })

  it('honours a custom retry label', () => {
    render(<ErrorState onRetry={() => {}} retryLabel="Reload targets" />)
    expect(screen.getByRole('button', { name: 'Reload targets' })).toBeInTheDocument()
  })

  it('defaults to copy that explains what happened and what to do next (§14)', () => {
    render(<ErrorState />)
    const text = screen.getByRole('alert').textContent || ''
    expect(text).toMatch(/could not load/i)
    expect(text).toMatch(/try again/i)
  })

  it('never exposes transport or database internals in default copy (§14)', () => {
    render(<ErrorState />)
    const text = (screen.getByRole('alert').textContent || '').toLowerCase()
    for (const leak of ['rpc', 'postgrest', 'pgrst', 'undefined', 'null', 'select ', 'fetch(']) {
      expect(text).not.toContain(leak)
    }
  })
})
