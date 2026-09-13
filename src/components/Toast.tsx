import { createContext, useContext, useState, ReactNode, useCallback } from 'react'
import { CheckCircle, XCircle, AlertCircle, X } from 'lucide-react'

type ToastType = 'success' | 'error' | 'info'

interface Toast {
  id: string
  type: ToastType
  message: string
  duration?: number
}

interface ToastContextType {
  toast: (type: ToastType, message: string) => void
  showToast: (message: string, type?: ToastType) => void
  success: (message: string) => void
  error: (message: string) => void
  info: (message: string) => void
}

const ToastContext = createContext<ToastContextType | null>(null)

export function useToast() {
  const context = useContext(ToastContext)
  if (!context) throw new Error('useToast must be used within ToastProvider')
  return context
}

export function ToastProvider({ children }: { children: ReactNode }) {
  const [toasts, setToasts] = useState<Toast[]>([])

  const addToast = useCallback((type: ToastType, message: string) => {
    const id = crypto.randomUUID()
    setToasts(prev => [...prev, { id, type, message }])
    window.setTimeout(() => setToasts(prev => prev.filter(t => t.id !== id)), 4000)
  }, [])

  const removeToast = useCallback((id: string) => setToasts(prev => prev.filter(t => t.id !== id)), [])
  const toast = useCallback((type: ToastType, message: string) => addToast(type, message), [addToast])
  const showToast = useCallback((message: string, type: ToastType = 'info') => {
    const types: ToastType[] = ['success', 'error', 'info']
    if (types.includes(message as ToastType)) addToast(message as ToastType, type)
    else addToast(type, message)
  }, [addToast])
  const success = useCallback((message: string) => addToast('success', message), [addToast])
  const error = useCallback((message: string) => addToast('error', message), [addToast])
  const info = useCallback((message: string) => addToast('info', message), [addToast])

  return (
    <ToastContext.Provider value={{ toast, showToast, success, error, info }}>
      {children}
      <div className="av-toast-region" aria-label="Notifications">
        {toasts.map(t => <ToastItem key={t.id} toast={t} onDismiss={() => removeToast(t.id)} />)}
      </div>
    </ToastContext.Provider>
  )
}

function ToastItem({ toast, onDismiss }: { toast: Toast; onDismiss: () => void }) {
  const duration = toast.duration || 4000
  const [isExiting, setIsExiting] = useState(false)
  const handleDismiss = () => {
    setIsExiting(true)
    window.setTimeout(onDismiss, 180)
  }
  const styles = {
    success: { bg: 'var(--av-success)', icon: <CheckCircle size={20} /> },
    error: { bg: 'var(--av-danger)', icon: <XCircle size={20} /> },
    info: { bg: 'var(--av-primary)', icon: <AlertCircle size={20} /> },
  }
  const { bg, icon } = styles[toast.type]

  return (
    <div
      className={`av-toast ${isExiting ? 'av-toast-exit' : 'av-toast-enter'}`}
      style={{ backgroundColor: bg }}
      role="alert"
      aria-live="polite"
    >
      <div className="av-toast-content">
        {icon}
        <span className="text-sm font-medium flex-1">{toast.message}</span>
        <button type="button" onClick={handleDismiss} className="av-toast-dismiss" aria-label="Dismiss notification">
          <X size={16} />
        </button>
      </div>
      <div className="av-toast-progress" style={{ animationDuration: `${duration}ms` }} />
    </div>
  )
}
