import { useEffect, useState } from 'react'
import AvenizeState from './AvenizeState'

type NetworkState = 'online' | 'offline' | 'reconnecting'

export default function NetworkStatusBanner() {
  const [state, setState] = useState<NetworkState>(() =>
    typeof navigator !== 'undefined' && !navigator.onLine ? 'offline' : 'online',
  )

  useEffect(() => {
    let reconnectTimer: number | undefined

    const handleOffline = () => {
      if (reconnectTimer !== undefined) window.clearTimeout(reconnectTimer)
      setState('offline')
    }

    const handleOnline = () => {
      setState('reconnecting')
      if (reconnectTimer !== undefined) window.clearTimeout(reconnectTimer)
      reconnectTimer = window.setTimeout(() => setState('online'), 1800)
    }

    window.addEventListener('offline', handleOffline)
    window.addEventListener('online', handleOnline)

    return () => {
      window.removeEventListener('offline', handleOffline)
      window.removeEventListener('online', handleOnline)
      if (reconnectTimer !== undefined) window.clearTimeout(reconnectTimer)
    }
  }, [])

  if (state === 'online') return null

  const isOffline = state === 'offline'

  return (
    <div
      data-avenize-network-status={state}
      className="pointer-events-none fixed left-1/2 top-16 z-[70] w-[min(92vw,560px)] -translate-x-1/2 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] shadow-lg"
    >
      <AvenizeState
        kind={isOffline ? 'offline' : 'reconnecting'}
        title={isOffline ? 'You’re offline' : 'Connection restored'}
        description={isOffline
          ? 'Your device has lost its network connection. Changes that have not been saved may not sync; keep this page open and retry when connected.'
          : 'Your device is back online. Avenize is restoring the connection; retry any action that did not complete.'}
        compact
      />
    </div>
  )
}
