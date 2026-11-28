import '@fontsource-variable/hanken-grotesk/wght.css'
import { StrictMode, Suspense, lazy, useEffect, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter } from 'react-router-dom'
import { App } from '@capacitor/app'
import { Capacitor } from '@capacitor/core'
import './styles/avenize.css'
import AppRoot from './App.tsx'
import { initErrorCapture } from './lib/errorCapture'
import { initSentry } from './lib/sentry'
import GlobalOrganismRuntime from './components/GlobalOrganismRuntime'
import { isNativeHandoffReturn, nativeCheckoutReturnUrl } from './lib/nativeCheckoutReturn'

const PremiumMotion = lazy(() => import('./components/PremiumMotion'))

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


function DeferredPremiumMotion() {
  const [enabled, setEnabled] = useState(false)

  useEffect(() => {
    const idleWindow = window as Window & {
      requestIdleCallback?: (callback: () => void, options?: { timeout: number }) => number
      cancelIdleCallback?: (handle: number) => void
    }

    if (idleWindow.requestIdleCallback) {
      const handle = idleWindow.requestIdleCallback(() => setEnabled(true), { timeout: 1500 })
      return () => idleWindow.cancelIdleCallback?.(handle)
    }

    const handle = window.setTimeout(() => setEnabled(true), 1000)
    return () => window.clearTimeout(handle)
  }, [])

  if (!enabled) return null
  return (
    <Suspense fallback={null}>
      <PremiumMotion />
    </Suspense>
  )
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
} else if (isNativeHandoffReturn(window.location.search)) {
  const params = new URLSearchParams(window.location.search)
  const reference = params.get('reference')
  if (reference) window.location.replace(nativeCheckoutReturnUrl(reference))
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <BrowserRouter>
      <GlobalOrganismRuntime />
      <DeferredPremiumMotion />
      <AppRoot />
    </BrowserRouter>
  </StrictMode>,
)
