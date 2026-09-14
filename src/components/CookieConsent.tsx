import { useState, useEffect } from 'react'
import { Link } from 'react-router-dom'
import { Cookie, X, Settings } from 'lucide-react'
import { AvenizeOverlay } from './ui'

type CookiePreferences = { essential: boolean; analytics: boolean; marketing: boolean; functional: boolean }

export default function CookieConsent() {
  const [showBanner, setShowBanner] = useState(false)
  const [showSettings, setShowSettings] = useState(false)
  const [preferences, setPreferences] = useState<CookiePreferences>({ essential: true, analytics: false, marketing: false, functional: false })

  useEffect(() => {
    const consent = localStorage.getItem('cookie_consent')
    if (!consent) {
      const timer = setTimeout(() => setShowBanner(true), 1000)
      return () => clearTimeout(timer)
    }
  }, [])

  const saveConsent = (prefs: CookiePreferences) => {
    localStorage.setItem('cookie_consent', JSON.stringify({ ...prefs, timestamp: new Date().toISOString() }))
    if (prefs.analytics) (window as any).gtag?.('consent', 'update', { analytics_storage: 'granted' })
    if (prefs.marketing) (window as any).gtag?.('consent', 'update', { ad_storage: 'granted' })
  }

  const handleAcceptAll = () => {
    const prefs = { essential: true, analytics: true, marketing: true, functional: true }
    setPreferences(prefs); saveConsent(prefs); setShowBanner(false); setShowSettings(false)
  }
  const handleRejectAll = () => {
    const prefs = { essential: true, analytics: false, marketing: false, functional: false }
    setPreferences(prefs); saveConsent(prefs); setShowBanner(false); setShowSettings(false)
  }
  const handleSavePreferences = () => { saveConsent({ ...preferences, essential: true }); setShowBanner(false); setShowSettings(false) }

  if (!showBanner) return null

  return (
    <>
      <div className="fixed bottom-0 left-0 right-0 z-[var(--av-layer-critical)] p-4 pb-[max(1rem,env(safe-area-inset-bottom))]">
        <div className="mx-auto max-w-4xl rounded-[var(--av-radius-lg)] border p-6 shadow-[var(--av-elevation-float)]" style={{ background: 'var(--av-surface-elevated)', borderColor: 'var(--av-border)' }}>
          <div className="flex items-start gap-4">
            <div className="hidden h-12 w-12 shrink-0 items-center justify-center rounded-full sm:flex" style={{ background: 'var(--av-warning-soft)' }}><Cookie className="h-6 w-6" style={{ color: 'var(--av-warning)' }} /></div>
            <div className="min-w-0 flex-1">
              <h3 className="mb-1 font-semibold" style={{ color: 'var(--av-text)' }}>We value your privacy</h3>
              <p className="mb-4 text-sm" style={{ color: 'var(--av-text-secondary)' }}>
                We use cookies to enhance your browsing experience, serve personalized content, and analyze our traffic. By clicking "Accept All", you consent to our use of cookies.{' '}
                <Link to="/cookies" className="font-medium underline underline-offset-2" style={{ color: 'var(--av-primary)' }}>Learn more</Link>
              </p>
              <div className="flex flex-col gap-2 sm:flex-row">
                <button type="button" onClick={() => setShowSettings(true)} className="inline-flex min-h-[44px] items-center justify-center gap-2 rounded-[var(--av-radius-sm)] border px-4 py-2 text-sm font-medium hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ borderColor: 'var(--av-border)', color: 'var(--av-text)' }}><Settings className="h-4 w-4" />Customize</button>
                <button type="button" onClick={handleRejectAll} className="min-h-[44px] rounded-[var(--av-radius-sm)] border px-4 py-2 text-sm font-medium hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ borderColor: 'var(--av-border)', color: 'var(--av-text)' }}>Reject All</button>
                <button type="button" onClick={handleAcceptAll} className="min-h-[44px] rounded-[var(--av-radius-sm)] px-4 py-2 text-sm font-medium focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ background: 'var(--av-primary)', color: 'var(--av-surface)' }}>Accept All</button>
              </div>
            </div>
            <button type="button" onClick={handleRejectAll} className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" aria-label="Dismiss cookie banner"><X className="h-5 w-5" style={{ color: 'var(--av-text-muted)' }} /></button>
          </div>
        </div>
      </div>

      <AvenizeOverlay open={showSettings} onOpenChange={setShowSettings} kind="sheet" side="bottom" ariaLabel="Cookie Preferences">
        <div className="mx-auto w-full max-w-4xl p-6">
          <div className="mb-6 flex items-center justify-between gap-4">
            <div className="flex items-center gap-3"><Settings className="h-5 w-5" style={{ color: 'var(--av-text)' }} /><h3 className="font-semibold" style={{ color: 'var(--av-text)' }}>Cookie Preferences</h3></div>
            <button type="button" onClick={() => setShowSettings(false)} className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-[var(--av-radius-sm)] hover:bg-[var(--av-primary-soft)]" aria-label="Close cookie settings"><X className="h-5 w-5" style={{ color: 'var(--av-text-muted)' }} /></button>
          </div>
          <div className="mb-6 space-y-4">
            <PreferenceRow title="Essential Cookies" description="Required for the website to function" enabled={true} locked />
            <PreferenceRow title="Analytics" description="Help us understand how visitors use our site" enabled={preferences.analytics} onToggle={() => setPreferences(p => ({ ...p, analytics: !p.analytics }))} />
            <PreferenceRow title="Marketing" description="Used to deliver relevant advertisements" enabled={preferences.marketing} onToggle={() => setPreferences(p => ({ ...p, marketing: !p.marketing }))} />
            <PreferenceRow title="Functional" description="Remember your preferences and settings" enabled={preferences.functional} onToggle={() => setPreferences(p => ({ ...p, functional: !p.functional }))} />
          </div>
          <div className="flex flex-col gap-3 sm:flex-row">
            <button type="button" onClick={handleSavePreferences} className="min-h-[44px] flex-1 rounded-[var(--av-radius-sm)] px-6 py-3 font-medium" style={{ background: 'var(--av-text)', color: 'var(--av-surface)' }}>Save Preferences</button>
            <button type="button" onClick={handleAcceptAll} className="min-h-[44px] flex-1 rounded-[var(--av-radius-sm)] px-6 py-3 font-medium" style={{ background: 'var(--av-primary)', color: 'var(--av-surface)' }}>Accept All</button>
          </div>
          <p className="mt-4 text-center text-xs" style={{ color: 'var(--av-text-muted)' }}>By clicking "Accept All", you consent to all cookies. You can update your preferences at any time.</p>
        </div>
      </AvenizeOverlay>
    </>
  )
}

function PreferenceRow({ title, description, enabled, onToggle, locked = false }: { title: string; description: string; enabled: boolean; onToggle?: () => void; locked?: boolean }) {
  return (
    <div className="flex items-center justify-between gap-4 rounded-[var(--av-radius-md)] border p-4" style={{ borderColor: 'var(--av-border)', background: 'var(--av-surface-2)' }}>
      <div><h4 className="font-medium" style={{ color: 'var(--av-text)' }}>{title}</h4><p className="text-sm" style={{ color: 'var(--av-text-secondary)' }}>{description}</p></div>
      {locked ? <span className="text-sm" style={{ color: 'var(--av-text-muted)' }}>Always on</span> : <button type="button" onClick={onToggle} role="switch" aria-checked={enabled} aria-label={`${title} ${enabled ? 'enabled' : 'disabled'}`} className="relative h-6 w-11 shrink-0 rounded-full transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ background: enabled ? 'var(--av-primary)' : 'var(--av-surface-3)' }}><span className="absolute top-1 h-4 w-4 rounded-full transition-transform" style={{ left: enabled ? '24px' : '4px', background: 'var(--av-surface)' }} /></button>}
    </div>
  )
}
