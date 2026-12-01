import { useState, useEffect } from 'react'
import { Link } from 'react-router-dom'
import { Cookie, X, Settings } from 'lucide-react'

type CookiePreferences = {
  essential: boolean
  analytics: boolean
  marketing: boolean
  functional: boolean
}

export default function CookieConsent() {
  const [showBanner, setShowBanner] = useState(false)
  const [showSettings, setShowSettings] = useState(false)
  const [preferences, setPreferences] = useState<CookiePreferences>({
    essential: true,
    analytics: false,
    marketing: false,
    functional: false,
  })

  // The manual Cloudflare Web Analytics loader is gated on analytics consent.
  // The connected production zone was inspected on 2026-11-28 and still has
  // dashboard auto_install enabled. That account setting must be disabled
  // before release; this client-side gate cannot prevent an auto-injected beacon.
  const ensureCloudflareAnalyticsLoaded = (prefs: CookiePreferences) => {
    if (!prefs.analytics || typeof document === 'undefined') return
    if (document.querySelector('script[data-avenize-cloudflare-analytics]')) return
    const script = document.createElement('script')
    script.async = true
    script.src = 'https://static.cloudflareinsights.com/beacon.min.js'
    script.dataset.cfBeacon = JSON.stringify({ token: '318252bafa3c41a0ac50cf50b95cee40' })
    script.dataset.avenizeCloudflareAnalytics = 'true'
    document.head.appendChild(script)
  }

  /**
   * Push the full consent state to gtag on every change.
   *
   * Both grant AND deny are sent explicitly. Consent Mode v2 defaults to denied,
   * so a rejection is only ever expressed by sending 'denied' — omitting it
   * leaves a visitor who previously granted analytics still granted.
   */
  const ensureGtmLoaded = (prefs: CookiePreferences) => {
    // GTM may contain marketing tags (e.g. Meta Pixel) as well as analytics
    // tags. Load the container when either purpose is granted; Consent Mode
    // remains the enforcement boundary for each individual tag category.
    if ((!prefs.analytics && !prefs.marketing) || typeof document === 'undefined') return
    const w = window as Window & { __avenizeGtmLoaded?: boolean }
    if (w.__avenizeGtmLoaded || document.querySelector('script[data-avenize-gtm]')) return
    const dataLayerWindow = window as Window & { dataLayer?: unknown[] }
    dataLayerWindow.dataLayer = dataLayerWindow.dataLayer || []
    dataLayerWindow.dataLayer.push({
      'gtm.start': new Date().getTime(),
      event: 'gtm.js',
      avenizeAnalyticsConsent: prefs.analytics,
      avenizeMarketingConsent: prefs.marketing,
    })
    const script = document.createElement('script')
    script.async = true
    script.src = 'https://www.googletagmanager.com/gtm.js?id=GTM-P5V9QWQX'
    script.dataset.avenizeGtm = 'true'
    document.head.appendChild(script)
    w.__avenizeGtmLoaded = true
  }

  const pushGtmConsentState = (prefs: CookiePreferences) => {
    if (typeof window === 'undefined') return
    const dataLayerWindow = window as Window & { dataLayer?: unknown[] }
    dataLayerWindow.dataLayer = dataLayerWindow.dataLayer || []
    dataLayerWindow.dataLayer.push({
      event: 'avenizeConsentUpdate',
      avenizeAnalyticsConsent: prefs.analytics,
      avenizeMarketingConsent: prefs.marketing,
      avenizeFunctionalConsent: prefs.functional,
    })
  }

  const applyConsentToGtag = (prefs: CookiePreferences) => {
    const gtag = (window as any).gtag
    if (typeof gtag !== 'function') return
    gtag('consent', 'update', {
      analytics_storage: prefs.analytics ? 'granted' : 'denied',
      ad_storage: prefs.marketing ? 'granted' : 'denied',
      ad_user_data: prefs.marketing ? 'granted' : 'denied',
      ad_personalization: prefs.marketing ? 'granted' : 'denied',
    })

    // Do not queue the GA4 config on initial page load: GTM can also be loaded
    // for marketing-only consent. Initialize GA4 only after analytics opt-in.
    const w = window as Window & { __avenizeGa4Configured?: boolean }
    if (prefs.analytics && !w.__avenizeGa4Configured) {
      gtag('config', 'G-Y3Z19CEEP8')
      w.__avenizeGa4Configured = true
    }
  }

  useEffect(() => {
    // Check if user has already made a choice
    const stored = localStorage.getItem('cookie_consent')
    if (!stored) {
      // Show banner after a short delay
      const timer = setTimeout(() => setShowBanner(true), 1000)
      return () => clearTimeout(timer)
    }
    // Replay the stored decision into Consent Mode on every load. index.html
    // starts every signal at 'denied'; without this replay a returning visitor
    // who had granted analytics is treated as denied again, so measurement
    // silently stops after the first visit.
    try {
      const parsed = JSON.parse(stored) as Partial<CookiePreferences>
      const restored: CookiePreferences = {
        essential: true,
        analytics: parsed.analytics === true,
        marketing: parsed.marketing === true,
        functional: parsed.functional === true,
      }
      // Seed the panel with the stored decision so reopening it shows what the
      // visitor actually chose rather than defaults.
      setPreferences(restored)
      applyConsentToGtag(restored)
      pushGtmConsentState(restored)
      ensureGtmLoaded(restored)
      ensureCloudflareAnalyticsLoaded(restored)
    } catch {
      // Malformed stored value: fall back to ASKING. Consent Mode stays at its
      // denied default, but suppressing the banner here would strand the
      // visitor with no way to ever make or change a choice.
      const timer = setTimeout(() => setShowBanner(true), 1000)
      return () => clearTimeout(timer)
    }
  }, [])

  // Consent must be withdrawable, not merely grantable. The banner never
  // returns once a choice is stored, so without an explicit entry point a
  // visitor who accepted could never revoke — which the Cookie Policy promises
  // they can. Opening the panel does NOT itself change consent: it only reveals
  // the controls, and the stored decision still stands until the visitor saves.
  useEffect(() => {
    const open = () => {
      setShowBanner(true)
      setShowSettings(true)
    }
    window.addEventListener('avenize:open-cookie-preferences', open)
    return () => window.removeEventListener('avenize:open-cookie-preferences', open)
  }, [])

  const handleAcceptAll = () => {
    setPreferences({
      essential: true,
      analytics: true,
      marketing: true,
      functional: true,
    })
    saveConsent({
      essential: true,
      analytics: true,
      marketing: true,
      functional: true,
    })
    setShowBanner(false)
  }

  const handleRejectAll = () => {
    saveConsent({
      essential: true,
      analytics: false,
      marketing: false,
      functional: false,
    })
    setShowBanner(false)
  }

  const handleSavePreferences = () => {
    saveConsent({
      ...preferences,
      essential: true, // Always required
    })
    setShowBanner(false)
    setShowSettings(false)
  }

  const saveConsent = (prefs: CookiePreferences) => {
    let previous: Partial<CookiePreferences> = {}
    try { previous = JSON.parse(localStorage.getItem('cookie_consent') || '{}') as Partial<CookiePreferences> } catch { /* no prior choice */ }
    localStorage.setItem('cookie_consent', JSON.stringify({
      ...prefs,
      timestamp: new Date().toISOString(),
    }))
    // Apply the full decision — grant AND revoke — so a changed or withdrawn
    // preference is always reflected in Consent Mode.
    applyConsentToGtag(prefs)
    pushGtmConsentState(prefs)
    ensureGtmLoaded(prefs)
    ensureCloudflareAnalyticsLoaded(prefs)
    window.dispatchEvent(new CustomEvent('avenize:consent-updated', { detail: prefs }))

    // Withdrawal takes effect in this document too: remove the consent-scoped
    // script and unload any already initialized third-party runtime by
    // navigating a fresh document. Stored denial is replayed before scripts.
    if ((previous.analytics === true && !prefs.analytics) || (previous.marketing === true && !prefs.marketing)) {
      document.querySelector('script[data-avenize-cloudflare-analytics]')?.remove()
      window.location.reload()
    }
  }

  if (!showBanner) return null

  return (
    <>
      {/* Backdrop */}
      {showSettings && (
        <div 
          className="fixed inset-0 bg-black/20 z-40"
          onClick={() => setShowSettings(false)}
        />
      )}

      {/* Banner — anchored to the bottom on desktop, but to the top on small
          screens. A bottom-anchored banner collides with bottom-of-form primary
          actions (e.g. the sign-in button) that a short viewport cannot scroll
          clear. */}
      <div className={`fixed inset-x-0 z-50 p-4 max-md:top-0 max-md:bottom-auto md:bottom-0 ${showSettings ? 'pb-4' : 'max-md:pb-4 md:pb-safe'}`}>
        <div className="max-w-4xl mx-auto max-h-[85dvh] overflow-y-auto">
          {showSettings ? (
            // Settings Panel
            <div className="bg-white rounded-2xl shadow-2xl border border-black/5 p-6 animate-slide-up">
              <div className="flex items-center justify-between mb-6">
                <div className="flex items-center gap-3">
                  <Settings className="w-5 h-5 text-black" />
                  <h3 className="font-semibold text-black">Cookie Preferences</h3>
                </div>
                <button
                  onClick={() => setShowSettings(false)}
                  className="p-2 hover:bg-black/10 rounded-lg transition"
                  aria-label="Close cookie settings"
                >
                  <X className="w-5 h-5 text-black" />
                </button>
              </div>

              <div className="space-y-4 mb-6">
                {/* Essential - Always On */}
                <div className="flex items-center justify-between p-4 bg-white rounded-xl">
                  <div>
                    <h4 className="font-medium text-black">Essential Cookies</h4>
                    <p className="text-sm text-black">Required for the website to function</p>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="text-sm text-black">Always on</span>
                    <div className="w-11 h-6 bg-[var(--av-primary)] rounded-full relative">
                      <div className="absolute right-1 top-1 w-4 h-4 bg-white rounded-full" />
                    </div>
                  </div>
                </div>

                {/* Analytics */}
                <div className="flex items-center justify-between p-4 bg-white rounded-xl">
                  <div>
                    <h4 className="font-medium text-black">Analytics</h4>
                    <p className="text-sm text-black">Help us understand how visitors use our site</p>
                  </div>
                  <button
                    role="switch" aria-label="Analytics cookies" aria-checked={preferences.analytics} onClick={() => setPreferences(p => ({ ...p, analytics: !p.analytics }))}
                    className={`w-11 h-6 rounded-full relative transition-colors ${
                      preferences.analytics ? 'bg-[var(--av-primary)]' : 'bg-white'
                    }`}
                  >
                    <div className={`absolute top-1 w-4 h-4 bg-white rounded-full transition-transform ${
                      preferences.analytics ? 'right-1' : 'left-1'
                    }`} />
                  </button>
                </div>

                {/* Marketing */}
                <div className="flex items-center justify-between p-4 bg-white rounded-xl">
                  <div>
                    <h4 className="font-medium text-black">Marketing</h4>
                    <p className="text-sm text-black">Used to deliver relevant advertisements</p>
                  </div>
                  <button
                    role="switch" aria-label="Marketing cookies" aria-checked={preferences.marketing} onClick={() => setPreferences(p => ({ ...p, marketing: !p.marketing }))}
                    className={`w-11 h-6 rounded-full relative transition-colors ${
                      preferences.marketing ? 'bg-[var(--av-primary)]' : 'bg-white'
                    }`}
                  >
                    <div className={`absolute top-1 w-4 h-4 bg-white rounded-full transition-transform ${
                      preferences.marketing ? 'right-1' : 'left-1'
                    }`} />
                  </button>
                </div>

                {/* Functional */}
                <div className="flex items-center justify-between p-4 bg-white rounded-xl">
                  <div>
                    <h4 className="font-medium text-black">Functional Cookies</h4>
                    <p className="text-sm text-black">Remember your preferences and settings</p>
                  </div>
                  <button
                    role="switch" aria-label="Functional cookies" aria-checked={preferences.functional} onClick={() => setPreferences(p => ({ ...p, functional: !p.functional }))}
                    className={`w-11 h-6 rounded-full relative transition-colors ${
                      preferences.functional ? 'bg-[var(--av-primary)]' : 'bg-white'
                    }`}
                  >
                    <div className={`absolute top-1 w-4 h-4 bg-white rounded-full transition-transform ${
                      preferences.functional ? 'right-1' : 'left-1'
                    }`} />
                  </button>
                </div>
              </div>

              <div className="flex flex-col sm:flex-row gap-3">
                <button
                  onClick={handleSavePreferences}
                  className="flex-1 px-6 py-3 bg-[var(--av-text)] text-white rounded-xl font-medium hover:bg-black/90 transition"
                >
                  Save Preferences
                </button>
                <button
                  onClick={handleAcceptAll}
                  className="flex-1 px-6 py-3 bg-[var(--av-brand-lime)] text-[var(--av-brand-obsidian)] rounded-xl font-medium hover:bg-[#C7E64D] transition"
                >
                  Accept All
                </button>
              </div>

              <p className="text-xs text-black text-center mt-4">
                By clicking "Accept All", you consent to all cookies. You can update your preferences at any time.
              </p>
            </div>
          ) : (
            // Main Banner
            <div className="bg-white rounded-2xl shadow-2xl border border-black/5 p-4 sm:p-6 animate-slide-up">
              <div className="flex items-start gap-3 sm:gap-4">
                <div className="hidden sm:flex items-center justify-center w-12 h-12 bg-amber-100 rounded-full shrink-0">
                  <Cookie className="w-6 h-6 text-[var(--av-warning)]" />
                </div>
                <div className="flex-1">
                  <h3 className="font-semibold text-black mb-1">
                    We value your privacy
                  </h3>
                  <p className="text-sm text-black mb-3 sm:mb-4">
                    <span className="sm:hidden">We use cookies to improve your experience and analyze traffic. </span>
                    <span className="hidden sm:inline">We use cookies to enhance your browsing experience, serve personalized content, and analyze our traffic. By clicking "Accept All", you consent to our use of cookies. </span>
                    <Link to="/cookies" className="text-[var(--av-brand-obsidian)] underline hover:no-underline">
                      Learn more
                    </Link>
                  </p>
                  <div className="flex flex-row gap-2">
                    <button
                      onClick={() => setShowSettings(true)}
                      className="flex-1 px-2 sm:px-4 min-h-11 bg-white border border-black/10 text-black rounded-lg text-xs sm:text-sm font-medium hover:bg-black/10 transition flex items-center justify-center gap-1.5 sm:gap-2"
                    >
                      <Settings className="w-4 h-4 shrink-0" />
                      Customize
                    </button>
                    <button
                      onClick={handleRejectAll}
                      className="flex-1 px-2 sm:px-4 min-h-11 bg-white border border-black/10 text-black rounded-lg text-xs sm:text-sm font-medium hover:bg-black/10 transition"
                    >
                      Reject All
                    </button>
                    <button
                      onClick={handleAcceptAll}
                      className="flex-1 px-2 sm:px-4 min-h-11 bg-[var(--av-brand-lime)] text-[var(--av-brand-obsidian)] rounded-lg text-xs sm:text-sm font-medium hover:bg-[#C7E64D] transition"
                    >
                      Accept All
                    </button>
                  </div>
                </div>
                <button
                  onClick={handleRejectAll}
                  className="p-2 min-h-11 min-w-11 flex items-center justify-center hover:bg-black/10 rounded-lg transition shrink-0"
                  aria-label="Dismiss cookie banner"
                >
                  <X className="w-5 h-5 text-black" />
                </button>
              </div>
            </div>
          )}
        </div>
      </div>

      <style>{`
        /* Transform-only entrance: animating opacity made the banner text
           transiently lighter, which axe (correctly) caught as a contrast
           failure mid-animation. Moving without fading keeps text contrast
           correct while the banner slides in. */
        @keyframes slide-up {
          from {
            transform: translateY(100%);
          }
          to {
            transform: translateY(0);
          }
        }
        .animate-slide-up {
          animation: slide-up 0.3s ease-out;
        }
        @media (prefers-reduced-motion: reduce) {
          .animate-slide-up {
            animation: none;
          }
        }
        .pb-safe {
          padding-bottom: max(1rem, env(safe-area-inset-bottom));
        }
      `}</style>
    </>
  )
}
