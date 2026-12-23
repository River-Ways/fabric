import { describe, it, expect, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { EntityList } from '../../../src/components/DemandActionCentre'

/**
 * The action centre must offer only moves the database will accept. A button
 * that is offered and then refused is a false promise, and the state machine in
 * SQL is the authority — this asserts the render honours it.
 */
const entity = (status: string, shareUrl: string | null = null) => [
  { id: 'Q-1', label: 'Quote for 2 units', status, meta: 'total 1,000', shareUrl },
]

function renderList(status: string, kind: 'quote' | 'request' | 'order' = 'quote', shareUrl: string | null = null) {
  return render(
    <EntityList
      title="Quotes"
      entity={kind}
      entities={entity(status, shareUrl)}
      onDone={vi.fn()}
      onToast={vi.fn()}
    />,
  )
}

describe('DemandActionCentre transitions', () => {
  it('offers a draft quote only the moves that are possible from draft', async () => {
    renderList('draft')
    await userEvent.click(screen.getByRole('button', { name: /Quote for 2 units/ }))

    expect(screen.getByRole('button', { name: '→ sent' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: '→ expired' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: '→ rejected' })).toBeInTheDocument()
    // The defect this locks: a draft could be marked accepted, recording a
    // customer decision that never happened.
    expect(screen.queryByRole('button', { name: '→ accepted' })).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: '→ converted' })).not.toBeInTheDocument()
  })

  it('offers an accepted quote conversion and nothing backwards', async () => {
    renderList('accepted')
    await userEvent.click(screen.getByRole('button', { name: /Quote for 2 units/ }))

    expect(screen.getByRole('button', { name: '→ converted' })).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: '→ sent' })).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: '→ draft' })).not.toBeInTheDocument()
  })

  it('says so instead of rendering an empty row for a terminal state', async () => {
    renderList('converted')
    await userEvent.click(screen.getByRole('button', { name: /Quote for 2 units/ }))

    expect(screen.getByText('No further moves')).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: /^→/ })).not.toBeInTheDocument()
  })

  it('keeps the customer link available on a sent quote', async () => {
    renderList('sent', 'quote', 'https://avenize.com/quote/abc')
    await userEvent.click(screen.getByRole('button', { name: /Quote for 2 units/ }))

    expect(screen.getByRole('button', { name: /copy/i })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: '→ accepted' })).toBeInTheDocument()
  })
})
