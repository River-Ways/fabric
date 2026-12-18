import { StrictMode, useEffect, useState, type ComponentType } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter, useLocation } from 'react-router-dom'
import { App as CapacitorApp } from '@capacitor/app'
import { Capacitor } from '@capacitor/core'
import './styles/avenize.css'
import AppRoot from './App.tsx'
import { initErrorCapture } from './lib/errorCapture'
import { initSentry } from './lib/sentry'
import GlobalOrganismRuntime from './components/GlobalOrganismRuntime'
import { isNativeHandoffReturn, nativeCheckoutReturnUrl } from './lib/nativeCheckoutReturn'

// Defer the optional animation engine until the authenticated workspace has
// rendered and the browser has spare time. Public pages and reduced-motion
// users never download GSAP, ScrollTrigger, or Lenis.
function DeferredPremiumMotion() {
  const location = useLocation()
  const [Motion, setMotion] = useState<ComponentType | null>(null)

  useEffect(() => {
    if (
      Motion ||
      !location.pathname.startsWith('/app') ||
      window.matchMedia('(prefers-reduced-motion: reduce)').matches
    ) return

    let cancelled = false
    let timeoutId: number | undefined
    let idleId: number | undefined
    const idleWindow = window as Window & {
      requestIdleCallback?: (callback: IdleRequestCallback, options?: IdleRequestOptions) => number
      cancelIdleCallback?: (handle: number) => void
    }

    const loadMotion = () => {
      void import('./components/PremiumMotion')
        .then(({ default: component }) => {
          if (!cancelled) setMotion(() => component)
        })
        .catch(() => {
          // Motion is an enhancement; its failure must never affect app access.
        })
    }

    if (idleWindow.requestIdleCallback) {
      idleId = idleWindow.requestIdleCallback(loadMotion, { timeout: 3000 })
    } else {
      timeoutId = window.setTimeout(loadMotion, 1200)
    }

    return () => {
      cancelled = true
      if (idleId !== undefined) idleWindow.cancelIdleCallback?.(idleId)
      if (timeoutId !== undefined) window.clearTimeout(timeoutId)
    }
  }, [location.pathname, Motion])

  return Motion ? <Motion /> : null
}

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
  void CapacitorApp.addListener('appUrlOpen', ({ url }: { url: string }) => {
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
