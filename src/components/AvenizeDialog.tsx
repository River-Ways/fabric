// Canonical in-app replacement for browser alert/confirm/prompt surfaces.
import { createContext, useCallback, useContext, useState } from 'react'
import Modal from './Modal'

interface DialogRequest {
  type: 'alert' | 'confirm' | 'prompt'
  title: string
  message: string
  defaultValue?: string
  resolve: (value: boolean | string | null) => void
}

interface AvenizeDialogContextValue {
  alert: (message: string, title?: string) => Promise<void>
  confirm: (message: string, title?: string) => Promise<boolean>
  prompt: (message: string, defaultValue?: string, title?: string) => Promise<string | null>
}

const AvenizeDialogContext = createContext<AvenizeDialogContextValue | null>(null)

export function AvenizeDialogProvider({ children }: { children: React.ReactNode }) {
  const [request, setRequest] = useState<DialogRequest | null>(null)

  const open = useCallback((next: Omit<DialogRequest, 'resolve'>) => new Promise<boolean | string | null>((resolve) => {
    setRequest({ ...next, resolve })
  }), [])

  const alert = useCallback(async (message: string, title = 'Avenize') => {
    await open({ type: 'alert', title, message })
  }, [open])

  const confirm = useCallback(async (message: string, title = 'Confirm action') => {
    return Boolean(await open({ type: 'confirm', title, message }))
  }, [open])

  const prompt = useCallback(async (message: string, defaultValue = '', title = 'Enter value') => {
    const value = await open({ type: 'prompt', title, message, defaultValue })
    return typeof value === 'string' ? value : null
  }, [open])

  const close = (value: boolean | string | null) => {
    const active = request
    setRequest(null)
    active?.resolve(value)
  }

  return (
    <AvenizeDialogContext.Provider value={{ alert, confirm, prompt }}>
      {children}
      <Modal isOpen={Boolean(request)} onClose={() => close(request?.type === 'confirm' ? false : null)} title={request?.title ?? 'Avenize'} size="sm">
        <div className="space-y-5 p-6">
          <p className="text-sm leading-6 text-[var(--av-text-secondary)] whitespace-pre-wrap">{request?.message}</p>
          {request?.type === 'prompt' && (
            <input
              autoFocus
              defaultValue={request.defaultValue ?? ''}
              data-avenize-dialog-input
              className="w-full rounded-[var(--av-radius-md)] border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm text-[var(--av-text)] outline-none focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary-soft)]"
            />
          )}
          <div className="flex justify-end gap-2">
            {request?.type !== 'alert' && (
              <button type="button" onClick={() => close(request?.type === 'confirm' ? false : null)} className="rounded-[var(--av-radius-md)] border border-[var(--av-border)] px-4 py-2 text-sm font-medium text-[var(--av-text)] hover:bg-[var(--av-surface-2)]">
                Cancel
              </button>
            )}
            <button
              type="button"
              onClick={() => {
                if (request?.type === 'prompt') {
                  const input = document.querySelector<HTMLInputElement>('[data-avenize-dialog-input]')
                  close(input?.value ?? '')
                } else {
                  close(true)
                }
              }}
              className="rounded-[var(--av-radius-md)] bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white hover:bg-[var(--av-primary-hover)]"
            >
              {request?.type === 'confirm' ? 'Confirm' : request?.type === 'prompt' ? 'Continue' : 'OK'}
            </button>
          </div>
        </div>
      </Modal>
    </AvenizeDialogContext.Provider>
  )
}

export function useAvenizeDialog() {
  const context = useContext(AvenizeDialogContext)
  if (!context) throw new Error('useAvenizeDialog must be used within AvenizeDialogProvider')
  return context
}