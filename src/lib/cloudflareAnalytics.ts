/**
 * Cloudflare Web Analytics — optional analytics only.
 *
 * The public site token is supplied at build time. Missing/invalid configuration
 * is a no-op. The caller must pass an explicit, persisted analytics-consent
 * decision; this module never reads consent or guesses a default.
 */
const BEACON_URL = 'https://static.cloudflareinsights.com/beacon.min.js'
const TOKEN_PATTERN = /^[a-f0-9]{32}$/i

function configuredToken(): string | undefined {
  const value = import.meta.env.VITE_CLOUDFLARE_WEB_ANALYTICS_TOKEN
  return typeof value === 'string' && TOKEN_PATTERN.test(value) ? value : undefined
}

export function syncCloudflareAnalyticsConsent(analyticsAllowed: boolean): void {
  if (typeof document === 'undefined' || typeof window === 'undefined') return

  const existing = document.querySelector<HTMLScriptElement>('script[data-avenize-cloudflare-analytics]')
  if (!analyticsAllowed) {
    existing?.remove()
    return
  }

  const token = configuredToken()
  if (!token || existing) return

  const script = document.createElement('script')
  script.type = 'module'
  script.async = true
  script.src = BEACON_URL
  script.dataset.cfBeacon = JSON.stringify({ token, spa: true })
  script.dataset.avenizeCloudflareAnalytics = 'true'
  document.head.appendChild(script)
}
