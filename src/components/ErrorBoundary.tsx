import { Component, ReactNode } from 'react'
import { AlertTriangle, RefreshCw, Home } from 'lucide-react'
import { qcLogger, issueReporter } from '../lib/quality-control'
import { captureException } from '../lib/sentry'
import { supabase } from '../lib/supabase'

interface Props {
  children: ReactNode
  fallback?: ReactNode
  onError?: (error: Error, errorInfo: any) => void
}

interface State {
  hasError: boolean
  error: Error | null
  errorId: string | null
}

export default class ErrorBoundary extends Component<Props, State> {
  constructor(props: Props) {
    super(props)
    this.state = { hasError: false, error: null, errorId: null }
  }

  static getDerivedStateFromError(error: Error): Partial<State> {
    return { hasError: true, error }
  }

  componentDidCatch(error: Error, errorInfo: any) {
    // Set the reference ID immediately. Telemetry must never prevent the
    // boundary from rendering its recovery UI.
    const errorId = typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
      ? crypto.randomUUID()
      : `err_${Date.now()}_${Math.random().toString(36).slice(2, 10)}`
    this.setState({ errorId })

    const page = typeof window !== 'undefined' ? window.location.pathname : 'unknown'
    const userAgent = typeof navigator !== 'undefined' ? navigator.userAgent : 'unknown'
    const context = {
      errorId,
      name: error.name,
      message: error.message,
      stack: error.stack,
      componentStack: errorInfo?.componentStack,
      page,
      userAgent,
    }

    // Each reporter is best-effort and isolated: a telemetry outage must not
    // create a second unhandled error while handling the original exception.
    try {
      qcLogger.error('React Error Boundary caught an error', context)
    } catch (reportingError) {
      console.error('[ErrorBoundary] QC logging failed', reportingError)
    }

    try {
      void issueReporter.reportBug(
        `UI Error: ${error.message.slice(0, 100)}`,
        `${error.name}: ${error.message}\n\nStack:\n${error.stack || 'No stack trace'}`,
        context
      ).catch((reportingError) => {
        console.error('[ErrorBoundary] Issue reporting failed', reportingError)
      })
    } catch (reportingError) {
      console.error('[ErrorBoundary] Issue reporting failed', reportingError)
    }

    try {
      captureException(error, { errorId, componentStack: errorInfo?.componentStack, page })
    } catch (reportingError) {
      console.error('[ErrorBoundary] Sentry capture failed', reportingError)
    }

    // React-boundary errors do not reach window.onerror, so explicitly send
    // them to the platform error feed as well as tenant analytics. The server
    // validates tenant attribution, limits ingest volume, and swallows failures.
    try {
      const clientEventId = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(errorId)
        ? errorId
        : undefined
      void import('../lib/businessOS').then(({ logPlatformError }) => {
        logPlatformError({
          source: 'frontend',
          severity: 'error',
          message: `React render error: ${error.name}: ${error.message}`.slice(0, 1000),
          sourceDetail: `react_error_boundary route=${page}; error_id=${errorId}`.slice(0, 500),
          stack: `${error.stack || ''}\n${String(errorInfo?.componentStack || '')}`.slice(0, 4000),
          clientEventId,
        })
      }).catch((reportingError) => {
        console.warn('[ErrorBoundary] Platform error ingest unavailable', reportingError)
      })
    } catch (reportingError) {
      console.warn('[ErrorBoundary] Platform error ingest unavailable', reportingError)
    }

    // Persist a compact, tenant-scoped diagnostic event for analytics.
    // The database RPC derives the authenticated user's business and rejects
    // cross-tenant attribution; reporting remains best-effort for signed-out pages.
    try {
      void supabase.rpc('record_analytics_event', {
        p_business_id: null,
        p_user_id: null,
        p_event_name: 'react_error_boundary',
        p_category: 'error',
        p_page: page,
        p_component: null,
        p_action: 'render_error',
        p_metadata: {
          error_id: errorId,
          error_name: error.name.slice(0, 120),
          message: error.message.slice(0, 1000),
          stack: (error.stack || '').slice(0, 12000),
          component_stack: String(errorInfo?.componentStack || '').slice(0, 12000),
        },
        p_duration_ms: null,
        p_session_id: null,
      } as any).then(({ error: telemetryError }) => {
        if (telemetryError) console.warn('[ErrorBoundary] Server-side diagnostic capture unavailable', telemetryError.message)
      }).catch((telemetryError) => {
        console.warn('[ErrorBoundary] Server-side diagnostic capture unavailable', telemetryError)
      })
    } catch (telemetryError) {
      console.warn('[ErrorBoundary] Server-side diagnostic capture unavailable', telemetryError)
    }

    try {
      this.props.onError?.(error, errorInfo)
    } catch (callbackError) {
      console.error('[ErrorBoundary] onError callback failed', callbackError)
    }
  }

  handleRetry = () => {
    this.setState({ hasError: false, error: null, errorId: null })
  }

  render() {
    if (this.state.hasError) {
      if (this.props.fallback) {
        return this.props.fallback
      }

      return (
        <div className="min-h-[400px] flex items-center justify-center p-8">
          <div className="text-center max-w-md">
            <div className="w-16 h-16 rounded-full bg-red-100 flex items-center justify-center mx-auto mb-4">
              <AlertTriangle size={32} className="text-[var(--av-danger)]" />
            </div>
            <h2 className="text-xl font-bold text-black mb-2">Something went wrong</h2>
            <p className="text-black mb-6">
              Please try again. If this keeps happening, share the reference ID with support.
            </p>

            {this.state.errorId && (
              <div className="mb-4 p-3 bg-black/10 rounded-lg">
                <p className="text-xs text-black">Reference ID</p>
                <p className="font-mono text-sm text-black/70">{this.state.errorId}</p>
              </div>
            )}

            <div className="space-y-3">
              <button
                onClick={this.handleRetry}
                className="w-full flex items-center justify-center gap-2 px-4 py-3 bg-[var(--av-primary)] text-white rounded-lg font-medium hover:bg-[var(--av-primary-hover)] transition"
              >
                <RefreshCw size={18} />
                Try Again
              </button>
              <button
                onClick={() => window.location.href = '/app'}
                className="w-full flex items-center justify-center gap-2 px-4 py-3 bg-white text-black rounded-lg font-medium hover:bg-white transition"
              >
                <Home size={18} />
                Go to Dashboard
              </button>
            </div>

            {/* Show detailed error in dev mode */}
            {import.meta.env.DEV && this.state.error && (
              <details className="mt-6 p-4 bg-[var(--av-danger-soft)] rounded-lg text-left">
                <summary className="text-xs font-medium text-[var(--av-danger)] cursor-pointer">
                  Technical Details
                </summary>
                <pre className="mt-2 p-2 bg-white rounded text-xs text-[var(--av-danger)] overflow-x-auto max-h-40">
                  {this.state.error.message}
                  {'\n\n'}
                  {this.state.error.stack?.split('\n').slice(0, 8).join('\n')}
                </pre>
              </details>
            )}
          </div>
        </div>
      )
    }

    return this.props.children
  }
}

// Hook for manual error reporting
export function useErrorReporting() {
  const reportError = async (title: string, error: Error | string, context?: Record<string, any>) => {
    const errorMessage = typeof error === 'string' ? error : error.message
    const errorStack = typeof error === 'string' ? undefined : error.stack

    qcLogger.error(title, { message: errorMessage, stack: errorStack, ...context })

    await issueReporter.reportBug(
      title,
      errorMessage,
      { stack: errorStack, ...context }
    )
  }

  return { reportError }
}
