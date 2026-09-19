import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from 'react'
import { AlertTriangle } from 'lucide-react'
import { AvenizeOverlay } from './ui'

export interface ConfirmOptions {
  title?: string
  confirmLabel?: string
  cancelLabel?: string
  tone?: 'default' | 'danger'
}

interface ConfirmRequest extends ConfirmOptions {
  message: string
  resolve: (confirmed: boolean) => void
}

interface AvenizeDialogContextValue {
  confirm: (message: string, options?: ConfirmOptions) => Promise<boolean>
}

const AvenizeDialogContext = createContext<AvenizeDialogContextValue | null>(null)

export function useAvenizeDialog(): AvenizeDialogContextValue {
  const context = useContext(AvenizeDialogContext)
  if (!context) throw new Error('useAvenizeDialog must be used within AvenizeDialogProvider')
  return context
}

export function AvenizeDialogProvider({ children }: { children: ReactNode }) {
  const [request, setRequest] = useState<ConfirmRequest | null>(null)
  // A pending request is resolved exactly once, either by a choice or by
  // dismissal, so callers awaiting `confirm()` can never hang.
  const settledRef = useRef(false)

  const confirm = useCallback(
    (message: string, options: ConfirmOptions = {}) =>
      new Promise<boolean>((resolve) => {
        settledRef.current = false
        setRequest({ message, ...options, resolve })
      }),
    [],
  )

  const settle = useCallback((confirmed: boolean) => {
    if (settledRef.current) return
    settledRef.current = true
    setRequest((current) => {
      current?.resolve(confirmed)
      return null
    })
  }, [])

  useEffect(() => {
    if (!request) return
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') settle(false)
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [request, settle])

  const tone = request?.tone ?? 'default'
  const title = request?.title ?? (tone === 'danger' ? 'Please confirm' : 'Confirm')

  return (
    <AvenizeDialogContext.Provider value={{ confirm }}>
      {children}
      <AvenizeOverlay
        open={Boolean(request)}
        onOpenChange={(open) => {
          if (!open) settle(false)
        }}
        kind="modal"
        side="center"
        ariaLabel={title}
      >
        {request && (
          <div className="w-full max-w-md rounded-[var(--av-radius-lg)] border border-[var(--av-border)] bg-[var(--av-surface)] p-6 shadow-[var(--av-shadow-float)]">
            <div className="flex items-start gap-3">
              <span
                className={`mt-0.5 inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-full ${
                  tone === 'danger'
                    ? 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]'
                    : 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]'
                }`}
                aria-hidden="true"
              >
                <AlertTriangle size={18} />
              </span>
              <div className="min-w-0 flex-1">
                <h2 className="text-base font-semibold text-[var(--av-text)]">{title}</h2>
                <p className="mt-1.5 text-sm leading-relaxed text-[var(--av-text-secondary)]">{request.message}</p>
              </div>
            </div>
            <div className="mt-6 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
              <button
                type="button"
                onClick={() => settle(false)}
                className="inline-flex min-h-[44px] items-center justify-center rounded-[var(--av-radius-sm)] border border-[var(--av-border)] px-4 text-sm font-medium text-[var(--av-text)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
              >
                {request.cancelLabel ?? 'Cancel'}
              </button>
              <button
                type="button"
                autoFocus
                onClick={() => settle(true)}
                className={`inline-flex min-h-[44px] items-center justify-center rounded-[var(--av-radius-sm)] px-4 text-sm font-semibold text-white transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] ${
                  tone === 'danger'
                    ? 'bg-[var(--av-danger)] hover:opacity-90'
                    : 'bg-[var(--av-primary)] hover:opacity-90'
                }`}
              >
                {request.confirmLabel ?? 'Confirm'}
              </button>
            </div>
          </div>
        )}
      </AvenizeOverlay>
    </AvenizeDialogContext.Provider>
  )
}