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
import './styles/avenize-redesign-closeout.css'
import './styles/avenize-public-constitution.css'
import './components/SarahChat'
import AppRoot from './App.tsx'
import { initErrorCapture } from './lib/errorCapture'
import { initSentry } from './lib/sentry'
import GlobalOrganismRuntime from './components/GlobalOrganismRuntime'
import PremiumMotion from './components/PremiumMotion'
import MarketingLaunchBridge from './components/MarketingLaunchBridge'
import { isNativeHandoffReturn, nativeCheckoutReturnUrl } from './lib/nativeCheckoutReturn'

// Mark the authenticated browser surface so the app-only visual system never
// changes the public Avenize marketing site.
if (typeof document !== 'undefined') {
  const host = window.location.hostname
  // Capacitor serves the native shell from https://localhost (androidScheme /
  // iosScheme are 'https'), so the host alone cannot distinguish the native app
  // from local development — it would classify the shipped app as the public
  // marketing surface.
  if (Capacitor.isNativePlatform() || host === 'app.avenize.com') {
    document.documentElement.dataset.avenizeSurface = 'app'
  } else if (host === 'avenize.com' || host === 'www.avenize.com' || host === 'localhost' || host === '127.0.0.1') {
    document.documentElement.dataset.avenizeSurface = 'public'
  }
}

initErrorCapture()
initSentry()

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
      if (parsed.protocol === 'com.avenize.app:' && parsed.host === 'checkout') {
        window.location.assign(`/app/subscription${parsed.search}`)
        return
      }
      if (parsed.protocol !== 'com.avenize.app:' || parsed.host !== 'auth' || parsed.pathname !== '/callback') return
      window.location.assign(`/auth/callback${parsed.search}${parsed.hash}`)
    } catch { /* Ignore unrelated or malformed native URLs. */ }
  })
} else if (isNativeHandoffReturn(window.location.search)) {
  // Payment finished in the system browser (the native shell sent the
  // provider here instead of into the WebView). Hand the reference back to
  // the app through the custom scheme, then stop rendering the web app.
  const params = new URLSearchParams(window.location.search)
  const reference = params.get('reference')
  if (reference) {
    window.location.replace(nativeCheckoutReturnUrl(reference))
  }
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
