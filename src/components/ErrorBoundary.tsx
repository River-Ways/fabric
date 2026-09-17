import { Component, ReactNode } from 'react'
import { issueReporter, qcLogger } from '../lib/quality-control'
import { captureException } from '../lib/sentry'
import { ErrorState } from './AsyncState'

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

  async componentDidCatch(error: Error, errorInfo: any) {
    const errorId = crypto.randomUUID()

    qcLogger.error('React Error Boundary caught an error', {
      errorId,
      name: error.name,
      message: error.message,
      stack: error.stack,
      componentStack: errorInfo?.componentStack,
    })

    await issueReporter.reportBug(
      `UI Error: ${error.message.slice(0, 100)}`,
      `${error.name}: ${error.message}\n\nStack:\n${error.stack || 'No stack trace'}`,
      {
        errorId,
        componentStack: errorInfo?.componentStack,
        page: window.location.pathname,
        userAgent: navigator.userAgent,
      }
    )

    // Sentry (no-op unless VITE_SENTRY_DSN is configured).
    captureException(error, {
      errorId,
      componentStack: errorInfo?.componentStack,
      page: window.location.pathname,
    })

    this.setState({ errorId })
    this.props.onError?.(error, errorInfo)
  }

  handleRetry = () => {
    this.setState({ hasError: false, error: null, errorId: null })
  }

  render() {
    if (this.state.hasError) {
      if (this.props.fallback) return this.props.fallback

      const reference = this.state.errorId ? `Reference: ${this.state.errorId}.` : ''

      return (
        <div className="min-h-[var(--av-layout-400px)] flex items-center justify-center p-8">
          <div className="w-full max-w-md">
            <ErrorState
              message={`We encountered an unexpected error. It has been logged automatically.${reference ? ` ${reference}` : ''}`}
              onRetry={this.handleRetry}
              retryLabel="Try again"
            />

            {import.meta.env.DEV && this.state.error && (
              <details className="mt-2 p-4 bg-[var(--av-danger-soft)] rounded-lg text-left">
                <summary className="text-xs font-medium text-[var(--av-danger)] cursor-pointer">
                  Technical details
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
