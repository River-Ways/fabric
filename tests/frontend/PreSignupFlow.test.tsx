import { useState } from 'react'
import { describe, expect, it, vi } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import PreSignupFlow from '../../src/components/PreSignupFlow'

vi.mock('../../src/lib/metaPixel', () => ({
  trackPreSignupComplete: vi.fn(),
  trackStartOnboarding: vi.fn(),
}))

function FlowHarness() {
  const [open, setOpen] = useState(false)
  return (
    <MemoryRouter>
      <button type="button" onClick={() => setOpen(true)}>Open quick start</button>
      <PreSignupFlow open={open} onClose={() => setOpen(false)} />
    </MemoryRouter>
  )
}

describe('PreSignupFlow accessibility', () => {
  it('exposes progress as a named, measurable progressbar', async () => {
    render(
      <MemoryRouter>
        <PreSignupFlow open onClose={vi.fn()} />
      </MemoryRouter>,
    )

    const progress = screen.getByRole('progressbar', { name: 'Onboarding progress' })
    expect(progress).toHaveAttribute('aria-valuemin', '1')
    expect(progress).toHaveAttribute('aria-valuemax', '3')
    expect(progress).toHaveAttribute('aria-valuenow', '1')
    expect(progress).toHaveAttribute('aria-valuetext', 'Step 1 of 3')
  })

  it('moves focus to the first choice whenever the step changes', async () => {
    render(
      <MemoryRouter>
        <PreSignupFlow open onClose={vi.fn()} />
      </MemoryRouter>,
    )

    const firstIndustry = screen.getByRole('button', { name: /Services & consulting/ })
    await waitFor(() => expect(firstIndustry).toHaveFocus())

    fireEvent.click(screen.getByRole('button', { name: /^Next/ }))
    const firstTeamSize = screen.getByRole('button', { name: '1–5 people' })
    await waitFor(() => {
      expect(firstTeamSize).toHaveFocus()
      expect(screen.getByRole('progressbar', { name: 'Onboarding progress' })).toHaveAttribute('aria-valuenow', '2')
    })

    fireEvent.click(screen.getByRole('button', { name: /^Next/ }))
    const firstOutcome = screen.getByRole('button', { name: /Know what is happening/ })
    await waitFor(() => {
      expect(firstOutcome).toHaveFocus()
      expect(screen.getByRole('progressbar', { name: 'Onboarding progress' })).toHaveAttribute('aria-valuenow', '3')
    })
  })

  it('returns focus to the opener after the dialog closes', async () => {
    render(<FlowHarness />)

    const opener = screen.getByRole('button', { name: 'Open quick start' })
    opener.focus()
    fireEvent.click(opener)

    await waitFor(() => expect(screen.getByRole('button', { name: /Services & consulting/ })).toHaveFocus())
    fireEvent.click(screen.getByRole('button', { name: 'Close onboarding' }))

    await waitFor(() => expect(opener).toHaveFocus())
    expect(screen.queryByRole('dialog')).toBeNull()
  })

  it('wraps keyboard focus at both ends of the dialog', async () => {
    render(
      <MemoryRouter>
        <PreSignupFlow open onClose={vi.fn()} />
      </MemoryRouter>,
    )

    const dialog = screen.getByRole('dialog')
    const close = screen.getByRole('button', { name: 'Close onboarding' })
    const next = screen.getByRole('button', { name: /^Next/ })

    close.focus()
    fireEvent.keyDown(dialog, { key: 'Tab', shiftKey: true })
    expect(next).toHaveFocus()

    next.focus()
    fireEvent.keyDown(dialog, { key: 'Tab' })
    expect(close).toHaveFocus()
  })
})
