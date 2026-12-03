import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it, vi } from 'vitest'
import AvenizeState from '../../../src/components/AvenizeState'

const stateKinds = [
  'loading',
  'first-use',
  'empty',
  'refreshing',
  'saving',
  'success',
  'error',
  'partial',
  'offline',
  'permission',
  'not-found',
  'no-results',
] as const

describe('AvenizeState', () => {
  it('renders all twelve canonical states with explicit copy', () => {
    for (const kind of stateKinds) {
      const { unmount } = render(
        <AvenizeState kind={kind} title={`State: ${kind}`} description="State description" />,
      )
      expect(screen.getByRole(kind === 'error' || kind === 'offline' || kind === 'permission' ? 'alert' : 'status')).toHaveTextContent(`State: ${kind}`)
      expect(screen.getByText('State description')).toBeInTheDocument()
      unmount()
    }
  })

  it('announces busy work and exposes a working recovery action', async () => {
    const user = userEvent.setup()
    const retry = vi.fn()
    const { rerender } = render(<AvenizeState kind="loading" title="Loading records" />)
    expect(screen.getByRole('status')).toHaveAttribute('aria-busy', 'true')

    rerender(<AvenizeState kind="error" title="Records unavailable" action={{ label: 'Retry', onClick: retry }} />)
    expect(screen.getByRole('alert')).toHaveTextContent('Records unavailable')
    await user.click(screen.getByRole('button', { name: 'Retry' }))
    expect(retry).toHaveBeenCalledTimes(1)
  })
})
