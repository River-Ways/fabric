import { useEffect, useRef, useState } from 'react'

type TurnstileOptions = {
  sitekey: string
  callback: (token: string) => void
  'expired-callback': () => void
  'error-callback': () => void
  theme?: 'light' | 'dark' | 'auto'
  size?: 'normal' | 'compact' | 'flexible'
}

declare global {
  interface Window {
    turnstile?: {
      render: (container: HTMLElement, options: TurnstileOptions) => string
      reset: (widgetId?: string) => void
      remove: (widgetId?: string) => void
    }
  }
}

let scriptPromise: Promise<void> | null = null

function loadTurnstileScript(): Promise<void> {
  if (window.turnstile) return Promise.resolve()
  if (scriptPromise) return scriptPromise

  scriptPromise = new Promise<void>((resolve, reject) => {
    const existing = document.querySelector<HTMLScriptElement>('script[data-avenize-turnstile]')
    if (existing) {
      existing.addEventListener('load', () => resolve(), { once: true })
      existing.addEventListener('error', () => reject(new Error('Turnstile script failed to load')), { once: true })
      return
    }

    const script = document.createElement('script')
    script.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit'
    script.async = true
    script.defer = true
    script.dataset.avenizeTurnstile = 'true'
    script.onload = () => resolve()
    script.onerror = () => reject(new Error('Turnstile script failed to load'))
    document.head.appendChild(script)
  }).catch(error => {
    scriptPromise = null
    throw error
  })

  return scriptPromise
}

type Props = {
  onToken: (token: string) => void
  resetKey?: number
  required?: boolean
}

export default function TurnstileWidget({ onToken, resetKey = 0, required = false }: Props) {
  const containerRef = useRef<HTMLDivElement>(null)
  const widgetIdRef = useRef<string | null>(null)
  const onTokenRef = useRef(onToken)
  const [scriptError, setScriptError] = useState(false)
  const siteKey = import.meta.env.VITE_TURNSTILE_SITE_KEY?.trim()

  useEffect(() => { onTokenRef.current = onToken }, [onToken])

  useEffect(() => {
    if (!siteKey) return
    let active = true
    void loadTurnstileScript().then(() => {
      if (!active || !containerRef.current || !window.turnstile) return
      widgetIdRef.current = window.turnstile.render(containerRef.current, {
        sitekey: siteKey,
        callback: token => onTokenRef.current(token),
        'expired-callback': () => onTokenRef.current(''),
        'error-callback': () => {
          onTokenRef.current('')
          setScriptError(true)
        },
        theme: 'light',
        size: 'flexible',
      })
    }).catch(() => setScriptError(true))

    return () => {
      active = false
      if (widgetIdRef.current) window.turnstile?.remove(widgetIdRef.current)
      widgetIdRef.current = null
    }
  }, [siteKey])

  useEffect(() => {
    if (widgetIdRef.current) window.turnstile?.reset(widgetIdRef.current)
  }, [resetKey])

  if (!siteKey) {
    return required
      ? <p role="alert" className="rounded-lg border border-red-300 bg-red-50 px-3 py-2 text-xs text-red-800">Bot protection is required but the Turnstile site key is not configured.</p>
      : null
  }

  return (
    <div className="space-y-2">
      <div ref={containerRef} className="min-h-[66px]" />
      {scriptError && <p role="alert" className="text-xs text-red-700">The security check could not load. Check your connection and try again.</p>}
    </div>
  )
}
