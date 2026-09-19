import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter } from 'react-router-dom'
import { App } from '@capacitor/app'
import { Capacitor } from '@capacitor/core'
import '@fontsource-variable/geist/wght.css'
import './index.css'
import './styles/app-brand-overrides.css'
import './styles/avenize-brand-final.css'
import './styles/accessibility-overrides.css'
import './styles/avenize-final-experience.css'
import './components/SarahChat'
import AppRoot from './App.tsx'
import { initErrorCapture } from './lib/errorCapture'
import { initSentry } from './lib/sentry'
import { track } from './lib/analytics'
import GlobalOrganismRuntime from './components/GlobalOrganismRuntime'
import PremiumMotion from './components/PremiumMotion'
import MarketingLaunchBridge from './components/MarketingLaunchBridge'

// Mark the authenticated browser surface so the app-only visual system never changes the public Avenize marketing site.
if (typeof document !== 'undefined') {
  const host = window.location.hostname
  if (host === 'app.avenize.com' || host === 'localhost' || host === '127.0.0.1') {
    document.documentElement.dataset.avenizeSurface = 'app'
  }
}

initErrorCapture()
initSentry()
track('app_loaded')

if (typeof window !== 'undefined') {
  const trackRoute = () => track('page_view', { path: window.location.pathname })
  window.addEventListener('popstate', trackRoute)
  window.addEventListener('hashchange', trackRoute)
}

const recoverableRuntimeError = (value: unknown) => {
  const message = value instanceof Error ? value.message : String(value ?? '')
  return /Failed to fetch dynamically imported module|Importing a module script failed|block checksum mismatch|Loading chunk/i.test(message)
}

const recoverRuntimeState = async () => {
  const key = 'avenize-runtime-recovery'
  if (sessionStorage.getItem(key) === '1') return
  sessionStorage.setItem(key, '1')
  try { const registrations = await navigator.serviceWorker?.getRegistrations(); await Promise.all((registrations ?? []).map((registration) => registration.unregister())) } catch { /* best effort */ }
  try { const cacheNames = await caches.keys(); await Promise.all(cacheNames.map((name) => caches.delete(name))) } catch { /* best effort */ }
  window.location.reload()
}

window.addEventListener('error', (event) => { if (recoverableRuntimeError(event.error) || recoverableRuntimeError(event.message)) void recoverRuntimeState() })
window.addEventListener('unhandledrejection', (event) => { if (recoverableRuntimeError(event.reason)) { event.preventDefault(); void recoverRuntimeState() } })

if (Capacitor.isNativePlatform()) {
  void App.addListener('appUrlOpen', ({ url }: { url: string }) => {
    try {
      const parsed = new URL(url)
      if (parsed.protocol !== 'com.avenize.app:' || parsed.host !== 'auth' || parsed.pathname !== '/callback') return
      window.location.assign(`/auth/callback${parsed.search}${parsed.hash}`)
    } catch { /* Ignore unrelated or malformed native URLs. */ }
  })
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <BrowserRouter>
      <GlobalOrganismRuntime />
      <PremiumMotion />
      <MarketingLaunchBridge />
      <AppRoot />
    </BrowserRouter>
  </StrictMode>,
)
