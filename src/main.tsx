import '@fontsource-variable/fraunces/wght.css'
import '@fontsource-variable/inter/wght.css'
import '@fontsource-variable/jetbrains-mono/wght.css'
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter } from 'react-router-dom'
import { App } from '@capacitor/app'
import { Capacitor } from '@capacitor/core'
import './styles/avenize.css'
import AppRoot from './App.tsx'
import { initErrorCapture } from './lib/errorCapture'
import { initSentry } from './lib/sentry'
import GlobalOrganismRuntime from './components/GlobalOrganismRuntime'
import PremiumMotion from './components/PremiumMotion'
import PWAInstallPrompt from './components/PWAInstallPrompt'
import { isNativeHandoffReturn, nativeCheckoutReturnUrl } from './lib/nativeCheckoutReturn'

// Mark the authenticated browser surface so the app-only visual system never
// changes the public Avenize marketing site.
if (typeof document !== 'undefined') {
  const host = window.location.hostname
  if (host === 'app.avenize.com') {
    document.documentElement.dataset.avenizeSurface = 'app'
  } else if (host === 'avenize.com' || host === 'www.avenize.com' || host === 'localhost' || host === '127.0.0.1') {
    document.documentElement.dataset.avenizeSurface = 'public'
  }
}

// Capture the browser install event before lazy routes mount. The prompt is
// retained only in memory and is consumed from an explicit user gesture.
type AvenizeInstallPrompt = Event & {
  prompt: () => Promise<void>
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed'; platform: string }>
}
type InstallPromptWindow = Window & { __avenizeInstallPrompt?: AvenizeInstallPrompt }
window.addEventListener('beforeinstallprompt', (event) => {
  event.preventDefault()
  ;(window as InstallPromptWindow).__avenizeInstallPrompt = event as AvenizeInstallPrompt
  window.dispatchEvent(new Event('avenize:pwa-install-available'))
})
window.addEventListener('appinstalled', () => {
  delete (window as InstallPromptWindow).__avenizeInstallPrompt
})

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
      if (parsed.protocol !== 'com.avenize.app:' || parsed.host !== 'auth' || parsed.pathname !== '/callback') return
      window.location.assign(`/auth/callback${parsed.search}${parsed.hash}`)
    } catch { /* Ignore unrelated or malformed native URLs. */ }
  })
} else if (isNativeHandoffReturn(window.location.search)) {
  const params = new URLSearchParams(window.location.search)
  const reference = params.get('reference')
  if (reference) {
    // Construct the destination from the fixed Avenize scheme, then verify
    // every navigation component before handing control to the OS. The query
    // value is opaque payment data only; it can never choose a redirect host.
    const handoff = new URL(nativeCheckoutReturnUrl(reference))
    if (
      handoff.protocol === 'com.avenize.app:' &&
      handoff.hostname === 'checkout' &&
      handoff.pathname === '/return'
    ) {
      // nosemgrep: javascript.browser.security.open-redirect.js-open-redirect -- the URL is built from a fixed custom scheme and checked for exact protocol, host, and path; the reference is encoded opaque payment data.
      window.location.replace(handoff.href)
    }
  }
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <BrowserRouter>
      <GlobalOrganismRuntime />
      <PremiumMotion />
      <AppRoot />
      <PWAInstallPrompt />
    </BrowserRouter>
  </StrictMode>,
)
