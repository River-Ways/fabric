import { fireEvent, render, screen } from '@testing-library/react'
import { describe, expect, it, vi } from 'vitest'
import { Shield } from 'lucide-react'
import EmptyState from '../../src/components/EmptyState'

describe('EmptyState', () => {
  it('renders an icon component type', () => {
    const { container } = render(<EmptyState icon={Shield} title="No approvals yet" />)

    expect(container.querySelector('svg')).toBeInTheDocument()
  })

  it('renders a pre-created React element without treating it as a component type', () => {
    render(
      <EmptyState
        icon={<Shield data-testid="configured-empty-icon" size={36} />}
        title="Governance not available"
      />,
    )

    expect(screen.getByTestId('configured-empty-icon')).toBeInTheDocument()
    expect(screen.getByTestId('configured-empty-icon')).toHaveAttribute('width', '36')
  })

  it('preserves arbitrary React nodes and uses non-submit action buttons', () => {
    const onCreate = vi.fn()
    render(
      <EmptyState
        icon={<span data-testid="custom-empty-icon">!</span>}
        title="No records"
        action={{ label: 'Create record', onClick: onCreate }}
      />,
    )

    expect(screen.getByTestId('custom-empty-icon')).toHaveTextContent('!')
    const action = screen.getByRole('button', { name: 'Create record' })
    expect(action).toHaveAttribute('type', 'button')
    fireEvent.click(action)
    expect(onCreate).toHaveBeenCalledTimes(1)
  })
})
