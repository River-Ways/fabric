import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from 'react'
import { AvenizeIcon } from './ui'

type ToastType = 'success' | 'error' | 'info'

interface ToastAction {
  label: string
  onClick: () => void
}

interface Toast {
  id: string
  type: ToastType
  message: string
  duration?: number
  action?: ToastAction
}

interface ToastContextType {
  toast: (type: ToastType, message: string) => void
  showToast: (message: string, type?: ToastType) => void
  success: (message: string) => void
  error: (message: string) => void
  info: (message: string) => void
  /**
   * Show a notification with a user-invoked follow-up action.
   * Use only when the caller can safely perform the action (for example,
   * reversing a completed archive through its authorized server operation).
   */
  toastWithAction: (type: ToastType, message: string, action: ToastAction, duration?: number) => void
}

const ToastContext = createContext<ToastContextType | null>(null)

export function useToast() {
  const context = useContext(ToastContext)
  if (!context) throw new Error('useToast must be used within ToastProvider')
  return context
}

export function ToastProvider({ children }: { children: ReactNode }) {
  const [toasts, setToasts] = useState<Toast[]>([])

  const addToast = useCallback((
    type: ToastType,
    message: string,
    action?: ToastAction,
    duration?: number,
  ) => {
    const id = globalThis.crypto?.randomUUID?.() ?? Math.random().toString(36).slice(2)
    setToasts((prev) => [
      ...prev.filter((toast) => toast.message !== message),
      { id, type, message, ...(action ? { action } : {}), ...(duration ? { duration } : {}) },
    ].slice(-4))
  }, [])

  const removeToast = useCallback((id: string) => {
    setToasts((prev) => prev.filter((toast) => toast.id !== id))
  }, [])

  const toast = useCallback((type: ToastType, message: string) => addToast(type, message), [addToast])
  const showToast = useCallback((message: string, type: ToastType = 'info') => {
    const types: ToastType[] = ['success', 'error', 'info']
    if (types.includes(message as ToastType)) addToast(message as ToastType, type)
    else addToast(type, message)
  }, [addToast])
  const success = useCallback((message: string) => addToast('success', message), [addToast])
  const error = useCallback((message: string) => addToast('error', message), [addToast])
  const info = useCallback((message: string) => addToast('info', message), [addToast])
  const toastWithAction = useCallback((
    type: ToastType,
    message: string,
    action: ToastAction,
    duration = 6000,
  ) => addToast(type, message, action, duration), [addToast])

  return (
    <ToastContext.Provider value={{ toast, showToast, success, error, info, toastWithAction }}>
      {children}
      <div className="av-feedback-region" role="region" aria-label="Notifications" aria-live="polite">
        {toasts.map((item) => (
          <ToastItem key={item.id} toast={item} onDismiss={() => removeToast(item.id)} />
        ))}
      </div>
    </ToastContext.Provider>
  )
}

function ToastItem({ toast, onDismiss }: { toast: Toast; onDismiss: () => void }) {
  const duration = toast.duration ?? 4000
  const [isExiting, setIsExiting] = useState(false)
  const exitTimerRef = useRef<number | null>(null)
  const dismissedRef = useRef(false)

  const dismiss = useCallback(() => {
    if (dismissedRef.current) return
    dismissedRef.current = true
    setIsExiting(true)
    exitTimerRef.current = window.setTimeout(onDismiss, 180)
  }, [onDismiss])

  const runAction = useCallback(() => {
    if (!toast.action || dismissedRef.current) return
    toast.action.onClick()
    dismiss()
  }, [toast.action, dismiss])

  useEffect(() => {
    const timer = window.setTimeout(dismiss, duration)
    return () => {
      window.clearTimeout(timer)
      if (exitTimerRef.current !== null) window.clearTimeout(exitTimerRef.current)
    }
  }, [dismiss, duration])

  const styles = {
    success: {
      icon: <AvenizeIcon name="success" size="md" />,
      className: 'text-[var(--av-success)] bg-[var(--av-success-soft)] border-[var(--av-success)]',
    },
    error: {
      icon: <AvenizeIcon name="alert" size="md" />,
      className: 'text-[var(--av-danger)] bg-[var(--av-danger-soft)] border-[var(--av-danger)]',
    },
    info: {
      icon: <AvenizeIcon name="help" size="md" />,
      className: 'text-[var(--av-text)] bg-[var(--av-surface)] border-[var(--av-border)]',
    },
  }[toast.type]

  return (
    <div
      className={`relative w-full overflow-hidden rounded-[var(--av-radius-md)] border shadow-[var(--av-shadow-float)] ${styles.className} ${isExiting ? 'animate-slide-out' : 'animate-slide-in'}`}
      role={toast.type === 'error' ? 'alert' : 'status'}
      aria-live={toast.type === 'error' ? 'assertive' : 'polite'}
    >
      <div className="flex items-center gap-3 px-4 py-3">
        <span aria-hidden="true">{styles.icon}</span>
        <span className="min-w-0 flex-1 break-words text-sm font-medium">{toast.message}</span>
        {toast.action && (
          <button
            type="button"
            onClick={runAction}
            className="inline-flex min-h-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] px-3 text-sm font-semibold text-[var(--av-primary)] hover:bg-black/5 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
          >
            {toast.action.label}
          </button>
        )}
        <button
          type="button"
          onClick={dismiss}
          className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-[var(--av-radius-sm)] hover:bg-black/5 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
          aria-label="Dismiss notification"
        >
          <AvenizeIcon name="close" size="sm" />
        </button>
      </div>
      <div
        className="toast-progress absolute bottom-0 left-0 h-0.5 w-full origin-left bg-current opacity-25"
        style={{ animationDuration: `${duration}ms` }}
      />
    </div>
  )
}
