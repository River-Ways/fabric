import { useState, useEffect, useCallback } from 'react'
import { Link } from 'react-router-dom'
import { Cookie, X, Settings } from 'lucide-react'
import {
  ACCEPT_ALL,
  DENY_ALL,
  readConsent,
  writeConsent,
  revokeAllConsent,
  type ConsentChoices,
} from '../lib/consent'

/**
 * Consent banner + preferences.
 *
 * Two things this deliberately does that the previous version did not:
 *   - It re-opens when consent is *revoked* elsewhere (the "Cookie settings"
 *     link dispatches `avenize:open-consent`), so consent stays changeable
 *     after the first decision rather than being a one-time prompt.
 *   - It records the decision through `lib/consent`, which owns the version
 *     and the Consent Mode mapping, so the four signals cannot drift apart.
 */

const OPEN_EVENT = 'avenize:open-consent'

/** Lets any page (e.g. the cookie policy) re-open the preferences panel. */
export function openConsentSettings(): void {
  if (typeof window !== 'undefined') window.dispatchEvent(new Event(OPEN_EVENT))
}

export default function CookieConsent() {
  const [showBanner, setShowBanner] = useState(false)
  const [showSettings, setShowSettings] = useState(false)
  const [preferences, setPreferences] = useState<ConsentChoices>(DENY_ALL)

  const syncFromStore = useCallback(() => {
    const existing = readConsent()
    if (!existing) return
    setPreferences({
      essential: true,
      functional: existing.functional,
      analytics: existing.analytics,
      marketing: existing.marketing,
      personalizedAdvertising: existing.personalizedAdvertising,
    })
  }, [])

  useEffect(() => {
    if (readConsent()) {
      syncFromStore()
      return
    }
    const timer = setTimeout(() => setShowBanner(true), 1000)
    return () => clearTimeout(timer)
  }, [syncFromStore])

  useEffect(() => {
    const open = () => {
      syncFromStore()
      setShowSettings(true)
      setShowBanner(true)
    }
    window.addEventListener(OPEN_EVENT, open)
    return () => window.removeEventListener(OPEN_EVENT, open)
  }, [syncFromStore])

  const decide = useCallback((choices: ConsentChoices) => {
    writeConsent(choices)
    setPreferences(choices)
    setShowBanner(false)
    setShowSettings(false)
  }, [])

  const handleRejectAll = () => decide(revokeAllConsent())

  if (!showBanner) return null

  const toggle = (key: Exclude<keyof ConsentChoices, 'essential'>) =>
    setPreferences(p => ({ ...p, [key]: !p[key] }))

  const rows: Array<{
    key: Exclude<keyof ConsentChoices, 'essential'>
    title: string
    detail: string
  }> = [
    {
      key: 'functional',
      title: 'Functional',
      detail: 'Remembers your preferences, such as theme and the workspace you were last in.',
    },
    {
      key: 'analytics',
      title: 'Analytics',
      detail: 'Aggregate product analytics that tell us which parts of Avenize are used and where they fail.',
    },
    {
      key: 'marketing',
      title: 'Marketing',
      detail: 'Measures which campaigns brought people to Avenize.',
    },
    {
      key: 'personalizedAdvertising',
      title: 'Personalized advertising',
      detail: 'Allows advertising providers to use your activity to personalise the ads you see. Separate from marketing.',
    },
  ]

  return (
    <>
      {showSettings && (
        <div
          className="fixed inset-0 bg-black/20 z-40"
          onClick={() => setShowSettings(false)}
        />
      )}

      <div className={`fixed bottom-0 left-0 right-0 z-50 p-4 ${showSettings ? 'pb-4' : 'pb-safe'}`}>
        <div className="max-w-4xl mx-auto">
          {showSettings ? (
            <div className="bg-white rounded-2xl shadow-2xl border border-black/5 p-6 animate-slide-up">
              <div className="flex items-center justify-between mb-6">
                <div className="flex items-center gap-3">
                  <Settings className="w-5 h-5 text-[var(--av-text)]" aria-hidden="true" />
                  <h2 className="font-semibold text-[var(--av-text)]">Cookie preferences</h2>
                </div>
                <button
                  onClick={() => setShowSettings(false)}
                  className="p-2 min-h-11 min-w-11 flex items-center justify-center hover:bg-black/10 rounded-lg transition"
                  aria-label="Close cookie settings"
                >
                  <X className="w-5 h-5 text-[var(--av-text)]" aria-hidden="true" />
                </button>
              </div>

              <div className="space-y-4 mb-6">
                <div className="flex items-start justify-between gap-4 p-4 bg-[var(--av-surface-2)] rounded-xl">
                  <div>
                    <h3 className="font-medium text-[var(--av-text)]">Essential</h3>
                    <p className="text-sm text-[var(--av-text-muted)]">
                      Required for sign-in and for the product to function. These cannot be switched off.
                    </p>
                  </div>
                  <span className="text-sm text-[var(--av-text-muted)] shrink-0">Always on</span>
                </div>

                {rows.map(row => (
                  <div key={row.key} className="flex items-start justify-between gap-4 p-4 bg-[var(--av-surface-2)] rounded-xl">
                    <div>
                      <h3 className="font-medium text-[var(--av-text)]">{row.title}</h3>
                      <p className="text-sm text-[var(--av-text-muted)]">{row.detail}</p>
                    </div>
                    <button
                      onClick={() => toggle(row.key)}
                      role="switch"
                      aria-checked={preferences[row.key]}
                      aria-label={`${row.title} cookies`}
                      className={`w-11 h-6 shrink-0 rounded-full relative transition-colors ${
                        preferences[row.key] ? 'bg-[var(--av-primary)]' : 'bg-[var(--av-border-strong)]'
                      }`}
                    >
                      <span
                        className={`absolute top-1 w-4 h-4 bg-white rounded-full transition-transform ${
                          preferences[row.key] ? 'right-1' : 'left-1'
                        }`}
                      />
                    </button>
                  </div>
                ))}
              </div>

              <div className="flex flex-col sm:flex-row gap-3">
                <button
                  onClick={() => decide(preferences)}
                  className="flex-1 px-6 py-3 min-h-11 bg-[var(--av-primary)] text-white rounded-xl font-medium hover:bg-[var(--av-primary-hover)] transition"
                >
                  Save preferences
                </button>
                <button
                  onClick={() => decide(ACCEPT_ALL)}
                  className="flex-1 px-6 py-3 min-h-11 bg-white border border-[var(--av-border-strong)] text-[var(--av-text)] rounded-xl font-medium hover:bg-black/5 transition"
                >
                  Accept all
                </button>
              </div>

              <p className="text-xs text-[var(--av-text-muted)] mt-4">
                You can change or withdraw this choice at any time from{' '}
                <Link to="/legal/cookies" className="text-[var(--av-primary)] hover:underline">Cookies</Link>.
              </p>
            </div>
          ) : (
            <div className="bg-white rounded-2xl shadow-2xl border border-black/5 p-6 animate-slide-up">
              <div className="flex items-start gap-4">
                <div className="hidden sm:flex items-center justify-center w-12 h-12 bg-[var(--av-warning-soft)] rounded-full shrink-0">
                  <Cookie className="w-6 h-6 text-[var(--av-warning)]" aria-hidden="true" />
                </div>
                <div className="flex-1">
                  <h2 className="font-semibold text-[var(--av-text)] mb-1">Your privacy choices</h2>
                  <p className="text-sm text-[var(--av-text-muted)] mb-4">
                    Essential cookies keep you signed in. Everything else — functional, analytics,
                    marketing and personalized advertising — is off until you allow it.{' '}
                    <Link to="/legal/cookies" className="text-[var(--av-primary)] hover:underline">Read the cookie policy</Link>
                  </p>
                  <div className="flex flex-col sm:flex-row gap-2">
                    <button
                      onClick={() => setShowSettings(true)}
                      className="px-4 min-h-11 bg-white border border-[var(--av-border-strong)] text-[var(--av-text)] rounded-lg text-sm font-medium hover:bg-black/5 transition flex items-center justify-center gap-2"
                    >
                      <Settings className="w-4 h-4" aria-hidden="true" />
                      Customize
                    </button>
                    <button
                      onClick={handleRejectAll}
                      className="px-4 min-h-11 bg-white border border-[var(--av-border-strong)] text-[var(--av-text)] rounded-lg text-sm font-medium hover:bg-black/5 transition"
                    >
                      Reject all
                    </button>
                    <button
                      onClick={() => decide(ACCEPT_ALL)}
                      className="px-4 min-h-11 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium hover:bg-[var(--av-primary-hover)] transition"
                    >
                      Accept all
                    </button>
                  </div>
                </div>
                <button
                  onClick={handleRejectAll}
                  className="p-2 min-h-11 min-w-11 flex items-center justify-center hover:bg-black/10 rounded-lg transition shrink-0"
                  aria-label="Dismiss and reject optional cookies"
                >
                  <X className="w-5 h-5 text-[var(--av-text)]" aria-hidden="true" />
                </button>
              </div>
            </div>
          )}
        </div>
      </div>

      <style>{`
        @keyframes slide-up {
          from {
            transform: translateY(100%);
            opacity: 0;
          }
          to {
            transform: translateY(0);
            opacity: 1;
          }
        }
        .animate-slide-up {
          animation: slide-up 0.3s ease-out;
        }
        @media (prefers-reduced-motion: reduce) {
          .animate-slide-up { animation: none; }
        }
        .pb-safe {
          padding-bottom: max(1rem, env(safe-area-inset-bottom));
        }
      `}</style>
    </>
  )
}
