import { useEffect, useState } from 'react'
import { ArrowRight, Check, Download, ExternalLink, ShieldCheck, Smartphone, Wifi } from 'lucide-react'

type InstallPromptEvent = Event & {
  prompt: () => Promise<void>
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed'; platform: string }>
}

declare global { interface Window { __avenizeInstallPrompt?: InstallPromptEvent } }

function isStandalone(): boolean {
  return window.matchMedia('(display-mode: standalone)').matches
    || (window.navigator as Navigator & { standalone?: boolean }).standalone === true
}

function installInstructions(): string {
  const ua = navigator.userAgent || ''
  if (/iPad|iPhone|iPod/.test(ua)) {
    return 'In Safari, tap Share, then choose Add to Home Screen.'
  }
  if (/Android/i.test(ua)) {
    return 'In Chrome, open the ⋮ menu and choose Install app or Add to Home screen.'
  }
  return 'In Chrome or Edge, open the browser menu and choose Install Avenize.'
}

function getInitialPrompt(): InstallPromptEvent | null {
  return typeof window === 'undefined' ? null : window.__avenizeInstallPrompt ?? null
}

function getInitialInstalled(): boolean {
  return typeof window !== 'undefined' && isStandalone()
}

export default function InstallPage() {
  const [promptEvent, setPromptEvent] = useState<InstallPromptEvent | null>(getInitialPrompt)
  const [message, setMessage] = useState('')
  const [installed, setInstalled] = useState<boolean>(getInitialInstalled)
  const [installing, setInstalling] = useState(false)

  useEffect(() => {
    const handleInstallAvailable = () => setPromptEvent(window.__avenizeInstallPrompt ?? null)
    const handlePromptConsumed = () => setPromptEvent(null)
    const handleInstalled = () => {
      setInstalled(true)
      setPromptEvent(null)
      setMessage('Avenize is installed. You can open it from your home screen.')
    }

    window.addEventListener('avenize:pwa-install-available', handleInstallAvailable)
    window.addEventListener('appinstalled', handleInstalled)
    window.addEventListener('avenize:pwa-install-consumed', handlePromptConsumed)
    return () => {
      window.removeEventListener('avenize:pwa-install-available', handleInstallAvailable)
      window.removeEventListener('appinstalled', handleInstalled)
      window.removeEventListener('avenize:pwa-install-consumed', handlePromptConsumed)
    }
  }, [])

  const install = async () => {
    if (installed || isStandalone()) {
      setInstalled(true)
      setMessage('Avenize is already installed on this device.')
      return
    }
    if (!promptEvent) {
      setMessage(installInstructions())
      return
    }

    setInstalling(true)
    try {
      await promptEvent.prompt()
      const choice = await promptEvent.userChoice
      delete window.__avenizeInstallPrompt
      if (choice.outcome === 'accepted') {
        setMessage('Avenize is being added to your device.')
      } else {
        setMessage('Installation was cancelled. You can install Avenize later from this page.')
      }
    } catch {
      setMessage(installInstructions())
    } finally {
      setPromptEvent(null)
      setInstalling(false)
    }
  }

  return (
    <main className="min-h-screen bg-[var(--av-surface,var(--av-brand-parchment))] text-[var(--av-text,var(--av-text))]">
      <div className="mx-auto flex min-h-screen w-full max-w-3xl flex-col px-5 py-8 sm:px-8 sm:py-14">
        <a href="https://avenize.com/" className="w-fit text-2xl font-semibold tracking-tight text-[var(--av-brand-navy)]" aria-label="Avenize home">avenize</a>

        <section className="my-auto py-12">
          <p className="mb-4 text-xs font-semibold uppercase tracking-[0.2em] text-[var(--av-success)]">Avenize for your device</p>
          <h1 className="max-w-2xl text-4xl font-semibold leading-tight tracking-tight sm:text-6xl">
            Your business, one tap away.
          </h1>
          <p className="mt-5 max-w-xl text-base leading-7 text-[var(--av-text-secondary)] sm:text-lg">
            Install Avenize on your Android phone, tablet or desktop. Keep your workspace close without searching for an app store.
          </p>

          <div className="mt-9 rounded-3xl border border-[var(--av-border)] bg-white p-5 shadow-[0_20px_60px_rgba(16,22,20,0.08)] sm:p-7">
            <div className="flex items-start gap-4">
              <div className="grid size-12 shrink-0 place-items-center rounded-2xl bg-[var(--av-brand-navy)] text-[var(--av-brand-parchment)]">
                <Smartphone size={24} aria-hidden="true" />
              </div>
              <div className="min-w-0 flex-1">
                <h2 className="text-lg font-semibold">Install Avenize</h2>
                <p className="mt-1 text-sm leading-6 text-[var(--av-text-secondary)]">
                  A secure, app-like experience powered by your browser. Your account and workspace stay on Avenize.
                </p>
              </div>
            </div>

            <button
              type="button"
              onClick={() => void install()}
              disabled={installing || installed}
              className="mt-6 inline-flex min-h-12 w-full items-center justify-center gap-2 rounded-xl bg-[var(--av-brand-navy)] px-5 py-3 font-semibold text-white transition hover:bg-[var(--av-success)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-brand-gold)] disabled:cursor-default disabled:opacity-75 sm:w-auto"
            >
              {installed ? <Check size={18} /> : <Download size={18} />}
              {installing ? 'Opening installer…' : installed ? 'Avenize installed' : 'Install Avenize'}
            </button>

            {message && (
              <p role="status" aria-live="polite" className="mt-4 rounded-xl bg-[var(--av-brand-parchment)] p-4 text-sm leading-6 text-[var(--av-brand-navy)]">
                {message}
              </p>
            )}

            <a href="https://app.avenize.com/app" className="mt-5 inline-flex items-center gap-2 text-sm font-semibold text-[var(--av-brand-navy)] underline-offset-4 hover:underline">
              Open Avenize in your browser <ArrowRight size={16} />
            </a>
          </div>

          <div className="mt-8 grid gap-4 sm:grid-cols-3">
            <div className="flex gap-3"><ShieldCheck className="mt-0.5 shrink-0 text-[var(--av-success)]" size={20} /><p className="text-sm leading-6 text-[var(--av-text-secondary)]">Official Avenize website. No third-party APK files.</p></div>
            <div className="flex gap-3"><Wifi className="mt-0.5 shrink-0 text-[var(--av-success)]" size={20} /><p className="text-sm leading-6 text-[var(--av-text-secondary)]">Reliable online workspace with supported offline shell behaviour.</p></div>
            <div className="flex gap-3"><Check className="mt-0.5 shrink-0 text-[var(--av-success)]" size={20} /><p className="text-sm leading-6 text-[var(--av-text-secondary)]">Updates arrive through the website, without manual APK updates.</p></div>
          </div>

          <p className="mt-8 max-w-2xl text-xs leading-5 text-[var(--av-text-secondary)]">
            If your browser does not show an install prompt, use its menu and select “Install app” or “Add to Home screen”. On iPhone and iPad, use Safari’s Share menu. Availability depends on browser support and device settings.
          </p>
        </section>

        <footer className="flex flex-wrap items-center justify-between gap-3 border-t border-[var(--av-border)] pt-5 text-xs text-[var(--av-text-secondary)]">
          <span>© Avenize</span>
          <a href="https://avenize.com/privacy" className="inline-flex items-center gap-1 hover:text-[var(--av-brand-navy)]">Privacy <ExternalLink size={12} /></a>
        </footer>
      </div>
    </main>
  )
}
