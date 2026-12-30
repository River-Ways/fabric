import { useState, type ReactNode } from 'react'
import { Turnstile } from '@marsidev/react-turnstile'

const CAPTCHA_ENABLED = import.meta.env.VITE_SUPABASE_CAPTCHA_ENABLED === 'true'
const TURNSTILE_SITE_KEY = (import.meta.env.VITE_TURNSTILE_SITE_KEY ?? '').trim()

type SupabaseCaptchaState = {
  enabled: boolean
  captchaToken: string | undefined
  ready: boolean
  widget: ReactNode
  reset: () => void
}

/**
 * Shared Turnstile state for Supabase Auth sign-in, sign-up and password reset.
 *
 * CAPTCHA is opt-in until the same Turnstile secret is configured in Supabase
 * Auth. When enabled, missing site-key/token fails closed at the form boundary.
 */
export function useSupabaseCaptcha(): SupabaseCaptchaState {
  const [token, setToken] = useState<string | null>(null)
  const [widgetKey, setWidgetKey] = useState(0)

  const reset = () => {
    setToken(null)
    setWidgetKey((current) => current + 1)
  }

  const ready = !CAPTCHA_ENABLED || (!!TURNSTILE_SITE_KEY && !!token)
  const widget: ReactNode = !CAPTCHA_ENABLED
    ? null
    : !TURNSTILE_SITE_KEY
      ? (
        <p role="alert" className="text-xs text-[var(--av-danger)]">
          Security verification is not configured on this deployment. Please try again later.
        </p>
      )
      : (
        <div className="flex justify-center" data-testid="supabase-turnstile">
          <Turnstile
            key={widgetKey}
            siteKey={TURNSTILE_SITE_KEY}
            onSuccess={setToken}
          />
        </div>
      )

  return {
    enabled: CAPTCHA_ENABLED,
    captchaToken: CAPTCHA_ENABLED ? token ?? undefined : undefined,
    ready,
    widget,
    reset,
  }
}
