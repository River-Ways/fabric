/**
 * Contract tests for the dialog adapter (§5: one primitive -> one canonical
 * implementation). These exercise the real component tree against the real
 * AvenizeOverlay — no mocks — so they fail if the adapter stops delegating.
 *
 * The accessibility contract matters here: AvenizeOverlay takes a single
 * `ariaLabel`, so a generic fallback would override the dialog's own title and
 * screen readers would announce every dialog as "Dialog".
 */
import { describe, expect, it, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '../../../src/components/ui/dialog'

function renderDialog(props: {
  open?: boolean
  onOpenChange?: (open: boolean) => void
  title?: string
  ariaLabel?: string
}) {
  const onOpenChange = props.onOpenChange ?? vi.fn()
  const result = render(
    <Dialog open={props.open ?? true} onOpenChange={onOpenChange}>
      <DialogContent ariaLabel={props.ariaLabel}>
        <DialogHeader>
          <DialogTitle>{props.title ?? 'Delete invoice'}</DialogTitle>
          <DialogDescription>This cannot be undone.</DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <button type="button">Cancel</button>
        </DialogFooter>
      </DialogContent>
    </Dialog>,
  )
  return { ...result, onOpenChange }
}

describe('dialog adapter', () => {
  it('renders nothing while closed', () => {
    renderDialog({ open: false })
    expect(screen.queryByRole('dialog')).toBeNull()
  })

  it('renders a single dialog role when open (§5 one overlay engine)', () => {
    renderDialog({})
    expect(screen.getAllByRole('dialog')).toHaveLength(1)
  })

  it('announces the real title, not a generic fallback', () => {
    renderDialog({ title: 'Delete invoice' })
    expect(screen.getByRole('dialog')).toHaveAttribute('aria-label', 'Delete invoice')
  })

  it('lets an explicit ariaLabel win over the title', () => {
    renderDialog({ title: 'Delete invoice', ariaLabel: 'Confirm deletion' })
    expect(screen.getByRole('dialog', { name: 'Confirm deletion' })).toBeInTheDocument()
  })

  it('falls back to a generic name when there is no title text', () => {
    render(
      <Dialog open onOpenChange={vi.fn()}>
        <DialogContent>
          <DialogTitle>
            <span>Untitled</span>
          </DialogTitle>
        </DialogContent>
      </Dialog>,
    )
    expect(screen.getByRole('dialog')).toHaveAttribute('aria-label', 'Dialog')
  })

  it('closes via the close button', async () => {
    const user = userEvent.setup()
    const { onOpenChange } = renderDialog({})
    await user.click(screen.getByRole('button', { name: 'Close dialog' }))
    expect(onOpenChange).toHaveBeenCalledWith(false)
  })

  it('closes on Escape (delegated to AvenizeOverlay, not reimplemented)', async () => {
    const user = userEvent.setup()
    const { onOpenChange } = renderDialog({})
    await user.keyboard('{Escape}')
    expect(onOpenChange).toHaveBeenCalledWith(false)
  })

  it('marks itself modal and locks body scroll while open', () => {
    renderDialog({})
    const dialog = screen.getByRole('dialog')
    expect(dialog).toHaveAttribute('aria-modal', 'true')
    expect(document.body.style.overflow).toBe('hidden')
  })
})