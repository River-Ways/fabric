import { useEffect, useRef, useState } from 'react'

type TurnstileApi = {
  render: (container: HTMLElement, options: {
    sitekey: string
    callback: (token: string) => void
    'expired-callback': () => void
    'error-callback': () => void
    theme?: 'light' | 'dark' | 'auto'
  }) => string
  remove: (widgetId: string) => void
}

declare global {
  interface Window {
    turnstile?: TurnstileApi
  }
}

const SCRIPT_URL = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit'

export default function TurnstileCaptcha({ onToken }: { onToken: (token: string | null) => void }) {
  const containerRef = useRef<HTMLDivElement>(null)
  const widgetRef = useRef<string | null>(null)
  const [status, setStatus] = useState<'loading' | 'ready' | 'error'>('loading')
  const siteKey = import.meta.env.VITE_TURNSTILE_SITE_KEY as string | undefined

  useEffect(() => {
    let disposed = false
    if (!siteKey) {
      setStatus('error')
      onToken(null)
      return
    }

    const renderWidget = () => {
      if (disposed || !window.turnstile || !containerRef.current || widgetRef.current) return
      try {
        widgetRef.current = window.turnstile.render(containerRef.current, {
          sitekey: siteKey,
          theme: 'light',
          callback: (token) => {
            if (disposed) return
            onToken(token)
            setStatus('ready')
          },
          'expired-callback': () => {
            if (disposed) return
            onToken(null)
            setStatus('error')
          },
          'error-callback': () => {
            if (disposed) return
            onToken(null)
            setStatus('error')
          },
        })
        setStatus('ready')
      } catch {
        onToken(null)
        setStatus('error')
      }
    }

    let script = document.querySelector<HTMLScriptElement>('script[data-avenize-turnstile]')
    if (!script) {
      script = document.createElement('script')
      script.src = SCRIPT_URL
      script.async = true
      script.defer = true
      script.dataset.avenizeTurnstile = 'true'
      document.head.appendChild(script)
    }

    if (window.turnstile) {
      renderWidget()
    } else {
      script.addEventListener('load', renderWidget)
      script.addEventListener('error', () => {
        if (!disposed) {
          onToken(null)
          setStatus('error')
        }
      }, { once: true })
    }

    return () => {
      disposed = true
      if (widgetRef.current && window.turnstile) {
        window.turnstile.remove(widgetRef.current)
        widgetRef.current = null
      }
    }
  }, [siteKey, onToken])

  return (
    <div className="space-y-2" aria-live="polite">
      <div ref={containerRef} className="min-h-[65px]" />
      {status === 'error' && (
        <p role="alert" className="text-xs text-[var(--av-danger)]">
          Security verification is unavailable. Refresh the page or contact support.
        </p>
      )}
      {!siteKey && (
        <p role="alert" className="text-xs text-[var(--av-danger)]">
          This deployment is missing its Turnstile site key. Sign-in and account creation are paused until security verification is configured.
        </p>
      )}
    </div>
  )
}
