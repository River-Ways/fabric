import { useEffect, useState } from 'react'

declare global { interface Window { __avenizeInstallPrompt?: InstallPromptEvent } }

type InstallPromptEvent = Event & {
  prompt: () => Promise<void>
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed'; platform: string }>
}

function getInitialInstallPrompt(): InstallPromptEvent | null {
  return typeof window === 'undefined' ? null : window.__avenizeInstallPrompt ?? null
}

function getInitialInstalled(): boolean {
  return typeof window !== 'undefined' && (window.matchMedia('(display-mode: standalone)').matches
    || (navigator as Navigator & { standalone?: boolean }).standalone === true)
}

export default function PWAInstallPrompt() {
  const [installPrompt, setInstallPrompt] = useState<InstallPromptEvent | null>(getInitialInstallPrompt)
  const [installed, setInstalled] = useState<boolean>(getInitialInstalled)
  const [helpOpen, setHelpOpen] = useState(false)

  useEffect(() => {
    if (getInitialInstalled()) return

    const onBeforeInstall = (event: Event) => {
      event.preventDefault()
      const promptEvent = event as InstallPromptEvent
      window.__avenizeInstallPrompt = promptEvent
      setInstallPrompt(promptEvent)
      window.dispatchEvent(new Event('avenize:pwa-install-available'))
    }
    const onInstalled = () => {
      setInstalled(true)
      setInstallPrompt(null)
      delete window.__avenizeInstallPrompt
      window.dispatchEvent(new Event('avenize:pwa-install-consumed'))
    }

    window.addEventListener('beforeinstallprompt', onBeforeInstall)
    const onPromptConsumed = () => {
      setInstallPrompt(null)
      delete window.__avenizeInstallPrompt
    }
    window.addEventListener('appinstalled', onInstalled)
    window.addEventListener('avenize:pwa-install-consumed', onPromptConsumed)
    return () => {
      window.removeEventListener('beforeinstallprompt', onBeforeInstall)
      window.removeEventListener('appinstalled', onInstalled)
      window.removeEventListener('avenize:pwa-install-consumed', onPromptConsumed)
    }
  }, [])

  if (installed || window.location.pathname === '/install') return null

  const install = async () => {
    if (!installPrompt) {
      setHelpOpen((open) => !open)
      return
    }
    try {
      await installPrompt.prompt()
      await installPrompt.userChoice
    } catch {
      setHelpOpen(true)
    } finally {
      setInstallPrompt(null)
      delete window.__avenizeInstallPrompt
      window.dispatchEvent(new Event('avenize:pwa-install-consumed'))
    }
  }

  return (
    <aside className="fixed bottom-4 left-4 right-4 z-[100] mx-auto max-w-md rounded-2xl border border-[var(--av-brand-gold)]/30 bg-[var(--av-brand-navy)] p-4 text-[var(--av-brand-parchment)] shadow-2xl md:bottom-6 md:right-6 md:left-auto">
      <div className="flex items-start gap-3">
        <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-[var(--av-brand-parchment)]/10 text-lg font-semibold">a</div>
        <div className="min-w-0 flex-1">
          <p className="font-semibold">Take Avenize with you</p>
          <p className="mt-1 text-sm text-[var(--av-brand-parchment)]/80">Install Avenize on your phone for quick, app-like access. No Play Store needed.</p>
          {helpOpen && (
            <p className="mt-2 text-sm text-[var(--av-brand-parchment)]/90">
              {/iPad|iPhone|iPod/.test(navigator.userAgent)
                ? 'In Safari, tap Share, then choose “Add to Home Screen”.'
                : /Android/i.test(navigator.userAgent)
                  ? 'In Chrome on Android, open the browser menu ⋮ and choose “Install app” or “Add to Home screen”.'
                  : 'Open your browser menu and look for “Install Avenize” or “Add to Home screen”.'}
            </p>
          )}
        </div>
        <button type="button" aria-label="Close install prompt" onClick={() => setInstalled(true)} className="rounded-lg px-2 py-1 text-[var(--av-brand-parchment)]/70 hover:bg-white/10">×</button>
      </div>
      <button type="button" onClick={() => void install()} className="mt-3 w-full rounded-xl bg-[var(--av-brand-parchment)] px-4 py-2.5 text-sm font-semibold text-[var(--av-brand-navy)] transition hover:bg-white">
        {installPrompt ? 'Install Avenize' : 'How to install'}
      </button>
    </aside>
  )
}
