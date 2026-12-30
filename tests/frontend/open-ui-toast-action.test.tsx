import { fireEvent, render, screen } from '@testing-library/react'
import { describe, expect, it, vi } from 'vitest'
import { ToastProvider, useToast } from '../../src/components/Toast'

function ToastActionTrigger({ onUndo }: { onUndo: () => void }) {
  const { toastWithAction } = useToast()

  return (
    <button
      type="button"
      onClick={() => toastWithAction('success', 'Record archived', { label: 'Undo', onClick: onUndo })}
    >
      Show notification
    </button>
  )
}

describe('ToastProvider action notifications', () => {
  it('exposes a keyboard-accessible action and invokes it once', () => {
    const onUndo = vi.fn()

    render(
      <ToastProvider>
        <ToastActionTrigger onUndo={onUndo} />
      </ToastProvider>,
    )

    fireEvent.click(screen.getByRole('button', { name: 'Show notification' }))
    expect(screen.getByRole('status')).toHaveTextContent('Record archived')

    const undoButton = screen.getByRole('button', { name: 'Undo' })
    expect(undoButton).toHaveAttribute('type', 'button')
    fireEvent.click(undoButton)

    expect(onUndo).toHaveBeenCalledTimes(1)
  })
})
