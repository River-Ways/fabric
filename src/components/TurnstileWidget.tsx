import { useEffect, useRef } from 'react'

type TurnstileRenderOptions = {
  sitekey: string
  callback: (token: string) => void
  'expired-callback'?: () => void
  'error-callback'?: () => void
  theme?: 'auto' | 'light' | 'dark'
  size?: 'normal' | 'compact'
}

type TurnstileApi = {
  render: (container: HTMLElement, options: TurnstileRenderOptions) => string
  reset: (widgetId?: string) => void
  remove: (widgetId: string) => void
}

declare global {
  interface Window {
    turnstile?: TurnstileApi
  }
}

const SCRIPT_ID = 'avenize-cloudflare-turnstile'
let scriptPromise: Promise<void> | null = null

export const turnstileSiteKey = import.meta.env.VITE_TURNSTILE_SITE_KEY?.trim() ?? ''
export const isTurnstileConfigured = Boolean(turnstileSiteKey)

function loadTurnstile(): Promise<void> {
  if (window.turnstile) return Promise.resolve()
  if (scriptPromise) return scriptPromise

  scriptPromise = new Promise((resolve, reject) => {
    let script = document.getElementById(SCRIPT_ID) as HTMLScriptElement | null
    if (!script) {
      script = document.createElement('script')
      script.id = SCRIPT_ID
      script.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit'
      script.async = true
      script.defer = true
      document.head.appendChild(script)
    }
    script.addEventListener('load', () => resolve(), { once: true })
    script.addEventListener('error', () => {
      scriptPromise = null
      reject(new Error('Cloudflare Turnstile could not be loaded.'))
    }, { once: true })
    if (window.turnstile) resolve()
  })
  return scriptPromise
}

type Props = {
  onTokenChange: (token: string | null) => void
  resetSignal?: number
  onError?: () => void
}

export default function TurnstileWidget({ onTokenChange, resetSignal = 0, onError }: Props) {
  const containerRef = useRef<HTMLDivElement>(null)
  const widgetIdRef = useRef<string | null>(null)
  const onTokenChangeRef = useRef(onTokenChange)
  const onErrorRef = useRef(onError)
  onTokenChangeRef.current = onTokenChange
  onErrorRef.current = onError

  useEffect(() => {
    if (!isTurnstileConfigured || !containerRef.current) return
    let disposed = false
    void loadTurnstile().then(() => {
      if (disposed || !containerRef.current || !window.turnstile) return
      widgetIdRef.current = window.turnstile.render(containerRef.current, {
        sitekey: turnstileSiteKey,
        theme: 'auto',
        callback: (token) => onTokenChangeRef.current(token),
        'expired-callback': () => onTokenChangeRef.current(null),
        'error-callback': () => {
          onTokenChangeRef.current(null)
          onErrorRef.current?.()
        },
      })
    }).catch((error: unknown) => {
      console.error('Turnstile initialization failed:', error)
      onTokenChangeRef.current(null)
      onErrorRef.current?.()
    })

    return () => {
      disposed = true
      if (widgetIdRef.current && window.turnstile) {
        window.turnstile.remove(widgetIdRef.current)
        widgetIdRef.current = null
      }
    }
  }, [])

  useEffect(() => {
    if (resetSignal > 0 && widgetIdRef.current && window.turnstile) {
      window.turnstile.reset(widgetIdRef.current)
      onTokenChangeRef.current(null)
    }
  }, [resetSignal])

  if (!isTurnstileConfigured) return null
  return <div ref={containerRef} className="min-h-[65px]" aria-label="Security verification" />
}
