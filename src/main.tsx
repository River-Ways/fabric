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
import { isNativeCheckoutReturnUrl, isNativeHandoffReturn, nativeCheckoutReturnUrl, pendingCheckout } from './lib/nativeCheckoutReturn'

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
  let handledNativeUrl: string | null = null
  const handleNativeUrl = (url: string) => {
    if (handledNativeUrl === url) return
    try {
      const parsed = new URL(url)
      if (parsed.protocol !== 'com.avenize.app:') return
      if (parsed.host === 'auth' && parsed.pathname === '/callback') {
        handledNativeUrl = url
        window.location.assign(`/auth/callback${parsed.search}${parsed.hash}`)
        return
      }
      if (isNativeCheckoutReturnUrl(url) && pendingCheckout()) {
        handledNativeUrl = url
        // Fixed same-origin route; the pending reference is recovered from the
        // native app's own storage and verified server-side after navigation.
        window.location.assign('/?nativeReturn=1')
      }
    } catch { /* Ignore unrelated or malformed native URLs. */ }
  }
  void App.addListener('appUrlOpen', ({ url }: { url: string }) => handleNativeUrl(url))
  // appUrlOpen covers warm starts; getLaunchUrl covers a deep link that started
  // the app from a terminated state.
  void App.getLaunchUrl()
    .then((launch) => { if (launch?.url) handleNativeUrl(launch.url) })
    .catch(() => { /* No launch URL is a normal cold-start state. */ })
} else if (isNativeHandoffReturn(window.location.search)) {
  // The browser opens a fixed custom-scheme URL. No query data controls a
  // redirect destination; the app retrieves its own pending reference.
  window.location.replace(nativeCheckoutReturnUrl())
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <BrowserRouter>
      <GlobalOrganismRuntime />
      <PremiumMotion />
      <AppRoot />
    </BrowserRouter>
  </StrictMode>,
)
