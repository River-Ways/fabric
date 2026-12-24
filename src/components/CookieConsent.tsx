import { useState, useEffect } from 'react'
import { Link } from 'react-router-dom'
import { Cookie, X, Settings } from 'lucide-react'
import { MEASUREMENT_ID } from '../lib/ga4'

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

  /**
   * Load the single approved Google Analytics destination through our
   * first-party gateway, and only after analytics consent has been stored.
   * GTM is intentionally not loaded: its published container has a second
   * GA4 destination and automatic user-data collection enabled.
   */
  const ensureGoogleTagLoaded = (prefs: CookiePreferences) => {
    if (!prefs.analytics || typeof document === 'undefined' || typeof window === 'undefined') return
    const w = window as Window & {
      __avenizeGoogleTagLoaded?: boolean
      __avenizeGoogleTagLoading?: boolean
      __avenizeGoogleTagConfigured?: boolean
      gtag?: (...args: unknown[]) => void
    }
    if (w.__avenizeGoogleTagLoaded || w.__avenizeGoogleTagLoading || document.querySelector('script[data-avenize-google-tag]')) return
    if (typeof w.gtag !== 'function') return

    // Consent update is queued before config and before the script request.
    // The initial page_view therefore cannot precede analytics consent.
    if (!w.__avenizeGoogleTagConfigured) {
      w.gtag('config', MEASUREMENT_ID)
      w.__avenizeGoogleTagConfigured = true
    }

    const script = document.createElement('script')
    script.async = true
    script.src = `/metrics/?id=${MEASUREMENT_ID}`
    script.dataset.avenizeGoogleTag = 'true'
    w.__avenizeGoogleTagLoading = true
    script.onload = () => {
      w.__avenizeGoogleTagLoaded = true
      w.__avenizeGoogleTagLoading = false
    }
    script.onerror = () => {
      w.__avenizeGoogleTagLoading = false
      script.remove()
    }
    document.head.appendChild(script)
  }

  const applyConsentToGtag = (prefs: CookiePreferences) => {
    const gtag = (window as any).gtag
    if (typeof gtag !== 'function') return
    gtag('consent', 'update', {
      analytics_storage: prefs.analytics ? 'granted' : 'denied',
      functionality_storage: prefs.functional ? 'granted' : 'denied',
      personalization_storage: prefs.functional ? 'granted' : 'denied',
      security_storage: 'granted',
      // Google advertising signals remain denied in this release. Marketing
      // consent controls the separate Meta Pixel, not Google user-data signals.
      ad_storage: 'denied',
      ad_user_data: 'denied',
      ad_personalization: 'denied',
    })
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
      ensureGoogleTagLoaded(restored)
      window.dispatchEvent(new CustomEvent('avenize:consent-updated'))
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
    try {
      previous = JSON.parse(localStorage.getItem('cookie_consent') || '{}') as Partial<CookiePreferences>
    } catch {
      // Malformed prior state is treated as no prior grant.
    }
    localStorage.setItem('cookie_consent', JSON.stringify({
      ...prefs,
      timestamp: new Date().toISOString(),
    }))
    // Apply the full decision — grant AND revoke — so a changed or withdrawn
    // preference is always reflected in Consent Mode and event listeners.
    applyConsentToGtag(prefs)
    ensureGoogleTagLoaded(prefs)
    window.dispatchEvent(new CustomEvent('avenize:consent-updated'))

    // Third-party tags cannot be reliably unloaded after execution. On
    // withdrawal, reload so the next document starts with denied defaults
    // and does not initialise an optional tag from the old page session.
    const withdrewOptionalConsent =
      (previous.analytics === true && !prefs.analytics) ||
      (previous.marketing === true && !prefs.marketing)
    if (withdrewOptionalConsent) window.location.reload()
  }

  if (!showBanner) return null

  return (
    <>
      {/* Backdrop */}
      {showSettings && (
        <div 
          className="fixed inset-0 bg-[var(--av-color-obsidian)]/20 z-40"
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
            <div className="bg-[var(--av-color-parchment)] rounded-2xl shadow-2xl border border-[var(--av-border)] p-6 animate-slide-up">
              <div className="flex items-center justify-between mb-6">
                <div className="flex items-center gap-3">
                  <Settings className="w-5 h-5 text-[var(--av-color-obsidian)]" />
                  <h3 className="font-semibold text-[var(--av-color-obsidian)]">Cookie Preferences</h3>
                </div>
                <button
                  onClick={() => setShowSettings(false)}
                  className="p-2 hover:bg-[var(--av-color-aged-paper)] rounded-lg transition"
                  aria-label="Close cookie settings"
                >
                  <X className="w-5 h-5 text-[var(--av-color-obsidian)]" />
                </button>
              </div>

              <div className="space-y-4 mb-6">
                {/* Essential - Always On */}
                <div className="flex items-center justify-between p-4 bg-[var(--av-color-parchment)] rounded-xl">
                  <div>
                    <h4 className="font-medium text-[var(--av-color-obsidian)]">Essential Cookies</h4>
                    <p className="text-sm text-[var(--av-color-obsidian)]">Required for the website to function</p>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="text-sm text-[var(--av-color-obsidian)]">Always on</span>
                    <div className="w-11 h-6 bg-[var(--av-primary)] rounded-full relative">
                      <div className="absolute right-1 top-1 w-4 h-4 bg-[var(--av-color-parchment)] rounded-full" />
                    </div>
                  </div>
                </div>

                {/* Analytics */}
                <div className="flex items-center justify-between p-4 bg-[var(--av-color-parchment)] rounded-xl">
                  <div>
                    <h4 className="font-medium text-[var(--av-color-obsidian)]">Analytics</h4>
                    <p className="text-sm text-[var(--av-color-obsidian)]">Help us understand how visitors use our site</p>
                  </div>
                  <button
                    role="switch" aria-label="Analytics cookies" aria-checked={preferences.analytics} onClick={() => setPreferences(p => ({ ...p, analytics: !p.analytics }))}
                    className={`w-11 h-6 rounded-full relative transition-colors ${
                      preferences.analytics ? 'bg-[var(--av-primary)]' : 'bg-[var(--av-color-parchment)]'
                    }`}
                  >
                    <div className={`absolute top-1 w-4 h-4 bg-[var(--av-color-parchment)] rounded-full transition-transform ${
                      preferences.analytics ? 'right-1' : 'left-1'
                    }`} />
                  </button>
                </div>

                {/* Marketing */}
                <div className="flex items-center justify-between p-4 bg-[var(--av-color-parchment)] rounded-xl">
                  <div>
                    <h4 className="font-medium text-[var(--av-color-obsidian)]">Marketing</h4>
                    <p className="text-sm text-[var(--av-color-obsidian)]">Used to deliver relevant advertisements</p>
                  </div>
                  <button
                    role="switch" aria-label="Marketing cookies" aria-checked={preferences.marketing} onClick={() => setPreferences(p => ({ ...p, marketing: !p.marketing }))}
                    className={`w-11 h-6 rounded-full relative transition-colors ${
                      preferences.marketing ? 'bg-[var(--av-primary)]' : 'bg-[var(--av-color-parchment)]'
                    }`}
                  >
                    <div className={`absolute top-1 w-4 h-4 bg-[var(--av-color-parchment)] rounded-full transition-transform ${
                      preferences.marketing ? 'right-1' : 'left-1'
                    }`} />
                  </button>
                </div>

                {/* Functional */}
                <div className="flex items-center justify-between p-4 bg-[var(--av-color-parchment)] rounded-xl">
                  <div>
                    <h4 className="font-medium text-[var(--av-color-obsidian)]">Functional</h4>
                    <p className="text-sm text-[var(--av-color-obsidian)]">Remember your preferences and settings</p>
                  </div>
                  <button
                    role="switch" aria-label="Functional cookies" aria-checked={preferences.functional} onClick={() => setPreferences(p => ({ ...p, functional: !p.functional }))}
                    className={`w-11 h-6 rounded-full relative transition-colors ${
                      preferences.functional ? 'bg-[var(--av-primary)]' : 'bg-[var(--av-color-parchment)]'
                    }`}
                  >
                    <div className={`absolute top-1 w-4 h-4 bg-[var(--av-color-parchment)] rounded-full transition-transform ${
                      preferences.functional ? 'right-1' : 'left-1'
                    }`} />
                  </button>
                </div>
              </div>

              <div className="flex flex-col sm:flex-row gap-3">
                <button
                  onClick={handleSavePreferences}
                  className="flex-1 px-6 py-3 bg-[var(--av-color-forest)] text-[var(--av-color-parchment)] rounded-xl font-medium hover:bg-[var(--av-color-deep-emerald)] transition"
                >
                  Save Preferences
                </button>
                <button
                  onClick={handleAcceptAll}
                  className="flex-1 px-6 py-3 bg-[var(--av-color-forest)] text-[var(--av-color-parchment)] rounded-xl font-medium hover:bg-[var(--av-color-deep-emerald)] transition"
                >
                  Accept All
                </button>
              </div>

              <p className="text-xs text-[var(--av-color-obsidian)] text-center mt-4">
                By clicking "Accept All", you consent to all cookies. You can update your preferences at any time.
              </p>
            </div>
          ) : (
            // Main Banner
            <div className="bg-[var(--av-color-parchment)] rounded-2xl shadow-2xl border border-[var(--av-border)] p-4 sm:p-6 animate-slide-up">
              <div className="flex items-start gap-3 sm:gap-4">
                <div className="hidden sm:flex items-center justify-center w-12 h-12 bg-[var(--av-warning-soft)] rounded-full shrink-0">
                  <Cookie className="w-6 h-6 text-[var(--av-warning)]" />
                </div>
                <div className="flex-1">
                  <h3 className="font-semibold text-[var(--av-color-obsidian)] mb-1">
                    We value your privacy
                  </h3>
                  <p className="text-sm text-[var(--av-color-obsidian)] mb-3 sm:mb-4">
                    <span className="sm:hidden">We use cookies to improve your experience and analyze traffic. </span>
                    <span className="hidden sm:inline">We use cookies to enhance your browsing experience, serve personalized content, and analyze our traffic. By clicking "Accept All", you consent to our use of cookies. </span>
                    <Link to="/cookies" className="text-[var(--av-color-forest)] underline hover:no-underline">
                      Learn more
                    </Link>
                  </p>
                  <div className="flex flex-row gap-2">
                    <button
                      onClick={() => setShowSettings(true)}
                      className="flex-1 px-2 sm:px-4 min-h-11 bg-[var(--av-color-parchment)] border border-[var(--av-border)] text-[var(--av-color-obsidian)] rounded-lg text-xs sm:text-sm font-medium hover:bg-[var(--av-color-aged-paper)] transition flex items-center justify-center gap-1.5 sm:gap-2"
                    >
                      <Settings className="w-4 h-4 shrink-0" />
                      Customize
                    </button>
                    <button
                      onClick={handleRejectAll}
                      className="flex-1 px-2 sm:px-4 min-h-11 bg-[var(--av-color-parchment)] border border-[var(--av-border)] text-[var(--av-color-obsidian)] rounded-lg text-xs sm:text-sm font-medium hover:bg-[var(--av-color-aged-paper)] transition"
                    >
                      Reject All
                    </button>
                    <button
                      onClick={handleAcceptAll}
                      className="flex-1 px-2 sm:px-4 min-h-11 bg-[var(--av-color-forest)] text-[var(--av-color-parchment)] rounded-lg text-xs sm:text-sm font-medium hover:bg-[var(--av-color-deep-emerald)] transition"
                    >
                      Accept All
                    </button>
                  </div>
                </div>
                <button
                  onClick={handleRejectAll}
                  className="p-2 min-h-11 min-w-11 flex items-center justify-center hover:bg-[var(--av-color-aged-paper)] rounded-lg transition shrink-0"
                  aria-label="Dismiss cookie banner"
                >
                  <X className="w-5 h-5 text-[var(--av-color-obsidian)]" />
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
