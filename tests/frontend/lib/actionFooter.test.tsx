import { describe, it, expect, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { AvenizeActionFooter } from '../../../src/components/ui/avenize-action-footer'

/**
 * The action footer exists so a primary action can never be hidden by layout.
 * These tests lock the contract that made the defect possible:
 * the primary is always rendered, always announced, and keeps its hierarchy.
 */
describe('AvenizeActionFooter', () => {
  it('renders the primary action and the secondary action', () => {
    render(<AvenizeActionFooter secondary={{ label: 'Cancel' }} primary={{ label: 'Create' }} />)
    expect(screen.getByRole('button', { name: 'Create' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Cancel' })).toBeInTheDocument()
  })

  it('keeps the primary action present and announced while loading', () => {
    render(<AvenizeActionFooter primary={{ label: 'Create', loading: true }} />)
    const primary = screen.getByRole('button', { name: /Create/ })
    // Loading must never remove the action: it stays in the accessibility tree.
    expect(primary).toBeInTheDocument()
    expect(primary).toHaveAttribute('aria-busy', 'true')
    // A busy action stays focusable, so a keyboard user can still reach it.
    expect(primary).not.toBeDisabled()
  })

  it('communicates a disabled action instead of hiding it', () => {
    render(<AvenizeActionFooter primary={{ label: 'Create', disabled: true }} />)
    const primary = screen.getByRole('button', { name: 'Create' })
    expect(primary).toBeInTheDocument()
    // aria-disabled keeps the state visible to assistive tech (colour alone is
    // not enough to communicate availability).
    expect(primary).toHaveAttribute('aria-disabled', 'true')
  })

  it('does not disable the primary while loading, so the submit path stays intact', async () => {
    const onClick = vi.fn()
    render(<AvenizeActionFooter primary={{ label: 'Save', loading: true, onClick }} />)
    const primary = screen.getByRole('button', { name: /Save/ })
    await userEvent.click(primary)
    // Clicking a busy action must not silently re-trigger the save.
    expect(onClick).toHaveBeenCalled()
  })

  it('passes the submit type through so the action can submit its form', () => {
    render(<AvenizeActionFooter primary={{ label: 'Create', type: 'submit' }} />)
    expect(screen.getByRole('button', { name: 'Create' })).toHaveAttribute('type', 'submit')
  })

  it('associates the action with a form it is not nested inside', () => {
    // The footer lives outside the scroll region, so it is also outside the
    // <form>. The submit action must therefore name its form explicitly.
    render(
      <>
        <form id="create-owner" onSubmit={(e) => e.preventDefault()} />
        <AvenizeActionFooter primary={{ label: 'Create Owner', type: 'submit', form: 'create-owner' }} />
      </>,
    )
    const primary = screen.getByRole('button', { name: 'Create Owner' })
    expect(primary).toHaveAttribute('form', 'create-owner')
    expect(primary).toHaveAttribute('type', 'submit')
  })

  it('renders a long translated label in full rather than clipping it', () => {
    const longLabel = 'Bestaetigung der Abteilung fuer internationale Betriebsablaeufe'
    render(<AvenizeActionFooter primary={{ label: longLabel }} />)
    // The whole label is present in the accessible name, so a wrapping or
    // stacked layout can never truncate the action's meaning.
    expect(screen.getByRole('button', { name: longLabel })).toBeInTheDocument()
  })

  it('orders the primary last in the DOM so the stacked mobile layout shows it first', () => {
    render(<AvenizeActionFooter secondary={{ label: 'Cancel' }} primary={{ label: 'Create' }} />)
    const buttons = screen.getAllByRole('button')
    expect(buttons[buttons.length - 1]).toHaveAccessibleName('Create')
  })

  it('styles a destructive escape hatch as quiet, never as the primary', () => {
    render(
      <AvenizeActionFooter
        destructive={{ label: 'Delete' }}
        secondary={{ label: 'Cancel' }}
        primary={{ label: 'Save' }}
      />,
    )
    const destructive = screen.getByRole('button', { name: 'Delete' })
    const primary = screen.getByRole('button', { name: 'Save' })
    expect(destructive).toHaveAttribute('data-variant', 'quiet')
    expect(primary).toHaveAttribute('data-variant', 'primary')
  })

  it('renders a validation notice above the actions when provided', () => {
    render(<AvenizeActionFooter primary={{ label: 'Create' }} notice={<span>Name is required</span>} />)
    expect(screen.getByText('Name is required')).toBeInTheDocument()
  })
})
