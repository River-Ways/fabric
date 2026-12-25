import { useEffect, useState } from 'react'

type InstallPromptEvent = Event & {
  prompt: () => Promise<void>
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed'; platform: string }>
}

export default function PWAInstallPrompt() {
  const [installPrompt, setInstallPrompt] = useState<InstallPromptEvent | null>(null)
  const [installed, setInstalled] = useState(false)
  const [helpOpen, setHelpOpen] = useState(false)

  useEffect(() => {
    const isStandalone = window.matchMedia('(display-mode: standalone)').matches
      || (navigator as Navigator & { standalone?: boolean }).standalone === true
    if (isStandalone) {
      setInstalled(true)
      return
    }

    if ('serviceWorker' in navigator) {
      window.addEventListener('load', () => {
        void navigator.serviceWorker.register('/sw.js', { scope: '/' }).catch((error) => {
          console.warn('[Avenize PWA] Service worker registration failed', error)
        })
      }, { once: true })
    }

    const onBeforeInstall = (event: Event) => {
      event.preventDefault()
      setInstallPrompt(event as InstallPromptEvent)
    }
    const onInstalled = () => {
      setInstalled(true)
      setInstallPrompt(null)
    }

    window.addEventListener('beforeinstallprompt', onBeforeInstall)
    window.addEventListener('appinstalled', onInstalled)
    return () => {
      window.removeEventListener('beforeinstallprompt', onBeforeInstall)
      window.removeEventListener('appinstalled', onInstalled)
    }
  }, [])

  if (installed) return null

  const install = async () => {
    if (!installPrompt) {
      setHelpOpen((open) => !open)
      return
    }
    await installPrompt.prompt()
    const choice = await installPrompt.userChoice
    if (choice.outcome === 'accepted') setInstallPrompt(null)
  }

  return (
    <aside className="fixed bottom-4 left-4 right-4 z-[100] mx-auto max-w-md rounded-2xl border border-[#D9A21B]/30 bg-[#12372A] p-4 text-[#F5F1E6] shadow-2xl md:bottom-6 md:right-6 md:left-auto">
      <div className="flex items-start gap-3">
        <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-[#F5F1E6]/10 text-lg font-semibold">a</div>
        <div className="min-w-0 flex-1">
          <p className="font-semibold">Take Avenize with you</p>
          <p className="mt-1 text-sm text-[#F5F1E6]/80">Install Avenize on your phone for quick, app-like access. No Play Store needed.</p>
          {helpOpen && (
            <p className="mt-2 text-sm text-[#F5F1E6]/90">
              In Chrome on Android, open the browser menu ⋮ and choose “Install app” or “Add to Home screen”.
            </p>
          )}
        </div>
        <button type="button" aria-label="Close install prompt" onClick={() => setInstalled(true)} className="rounded-lg px-2 py-1 text-[#F5F1E6]/70 hover:bg-white/10">×</button>
      </div>
      <button type="button" onClick={() => void install()} className="mt-3 w-full rounded-xl bg-[#F5F1E6] px-4 py-2.5 text-sm font-semibold text-[#12372A] transition hover:bg-white">
        {installPrompt ? 'Install Avenize' : 'How to install'}
      </button>
    </aside>
  )
}
