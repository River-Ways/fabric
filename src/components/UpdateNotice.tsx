import { useEffect, useState } from 'react'
import { useAuth } from '../lib/AuthContext'

type BuildInfo = { buildId?: unknown }

export default function UpdateNotice() {
  const { session } = useAuth()
  const [updateAvailable, setUpdateAvailable] = useState(false)
  const [dismissed, setDismissed] = useState(false)

  useEffect(() => {
    if (!session?.user?.id || __AVENIZE_BUILD_ID__ === 'local') return

    let active = true
    let checking = false

    const checkForUpdate = async () => {
      if (!navigator.onLine || document.visibilityState !== 'visible' || checking) return
      checking = true
      try {
        const response = await fetch('/build-info.json', {
          cache: 'no-store',
          credentials: 'same-origin',
          headers: { Accept: 'application/json' },
        })
        if (!response.ok) return
        const info = await response.json() as BuildInfo
        if (active && typeof info.buildId === 'string' && info.buildId !== __AVENIZE_BUILD_ID__) {
          setUpdateAvailable(true)
        }
      } catch {
        // Update checks are advisory. A network failure must never affect work.
      } finally {
        checking = false
      }
    }

    void checkForUpdate()
    const interval = window.setInterval(() => { void checkForUpdate() }, 5 * 60 * 1000)
    const onFocus = () => { void checkForUpdate() }
    const onVisibility = () => {
      if (document.visibilityState === 'visible') void checkForUpdate()
    }
    window.addEventListener('focus', onFocus)
    window.addEventListener('online', onFocus)
    document.addEventListener('visibilitychange', onVisibility)

    return () => {
      active = false
      window.clearInterval(interval)
      window.removeEventListener('focus', onFocus)
      window.removeEventListener('online', onFocus)
      document.removeEventListener('visibilitychange', onVisibility)
    }
  }, [session?.user?.id])

  if (!updateAvailable || dismissed) return null

  return (
    <aside
      role="status"
      aria-live="polite"
      className="fixed bottom-4 right-4 z-[90] w-[min(420px,calc(100%-2rem))] rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 text-[var(--av-text)] shadow-xl"
    >
      <p className="text-sm font-semibold">Avenize has been updated</p>
      <p className="mt-1 text-sm text-[var(--av-text-muted)]">
        Your current session will keep running. Save any open changes, then refresh when convenient.
      </p>
      <div className="mt-3 flex flex-wrap justify-end gap-2">
        <button
          type="button"
          onClick={() => setDismissed(true)}
          className="min-h-10 rounded-lg px-3 text-sm font-medium text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-2)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-primary)]"
        >
          Later
        </button>
        <button
          type="button"
          onClick={() => window.location.reload()}
          className="min-h-10 rounded-lg bg-[var(--av-primary)] px-4 text-sm font-semibold text-white hover:bg-[var(--av-primary-hover)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-primary)]"
        >
          Refresh now
        </button>
      </div>
    </aside>
  )
}
