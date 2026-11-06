import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it, vi } from 'vitest'
import { AvenizeSegmentedControl } from '../../../src/components/AvenizeSegmentedControl'

describe('AvenizeSegmentedControl', () => {
  it('exposes a labelled pressed-button group and reports selection changes', async () => {
    const user = userEvent.setup()
    const onChange = vi.fn()
    render(
      <AvenizeSegmentedControl
        label="Project views"
        items={[
          { id: 'list', label: 'List', count: 4 },
          { id: 'board', label: 'Board' },
        ]}
        value="list"
        onChange={onChange}
      />,
    )

    const group = screen.getByRole('group', { name: 'Project views' })
    expect(group).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /list 4/i })).toHaveAttribute('aria-pressed', 'true')
    const board = screen.getByRole('button', { name: 'Board' })
    expect(board).toHaveAttribute('aria-pressed', 'false')

    await user.click(board)
    expect(onChange).toHaveBeenCalledWith('board')
  })
})
