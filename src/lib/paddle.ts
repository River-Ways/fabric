import { getStoredAttribution } from './attribution'

type PaddleInstance = {
  Checkout: {
    open: (options: {
      transactionId: string
      settings?: {
        displayMode?: 'overlay' | 'inline'
        variant?: 'one-page' | 'multi-page'
        theme?: 'light' | 'dark'
        locale?: string
        successUrl?: string
      }
    }) => void
  }
}

declare global {
  interface Window {
    Paddle?: {
      Initialize: (options: { token: string; environment?: 'sandbox' }) => void
    } & PaddleInstance
  }
}

let paddlePromise: Promise<PaddleInstance> | null = null

function loadPaddleScript() {
  if (window.Paddle) return Promise.resolve(window.Paddle as PaddleInstance)
  if (paddlePromise) return paddlePromise
  paddlePromise = new Promise((resolve, reject) => {
    const existing = document.querySelector<HTMLScriptElement>('script[data-paddle-js]')
    if (existing) {
      existing.addEventListener('load', () => window.Paddle ? resolve(window.Paddle as PaddleInstance) : reject(new Error('Paddle.js loaded without Paddle')))
      existing.addEventListener('error', () => reject(new Error('Could not load Paddle.js')))
      return
    }
    const script = document.createElement('script')
    script.src = 'https://cdn.paddle.com/paddle/v2/paddle.js'
    script.async = true
    script.dataset.paddleJs = 'true'
    script.onload = () => window.Paddle ? resolve(window.Paddle as PaddleInstance) : reject(new Error('Paddle.js loaded without Paddle'))
    script.onerror = () => reject(new Error('Could not load Paddle.js'))
    document.head.appendChild(script)
  })
  return paddlePromise
}

export async function openPaddleCheckout(transactionId: string) {
  const token = import.meta.env.VITE_PADDLE_CLIENT_TOKEN as string | undefined
  if (!token) throw new Error('International checkout is not configured')
  const paddle = await loadPaddleScript()
  if (!window.Paddle) throw new Error('Paddle checkout is unavailable')
  window.Paddle.Initialize({
    token,
    ...(import.meta.env.VITE_PADDLE_ENVIRONMENT === 'sandbox' ? { environment: 'sandbox' } : {}),
  })
  paddle.Checkout.open({
    transactionId,
    settings: {
      displayMode: 'overlay',
      variant: 'one-page',
      theme: 'light',
      locale: 'en',
      successUrl: `${window.location.origin}/app/subscription?provider=paddle&reference=${encodeURIComponent(transactionId)}`,
    },
  })
}

export function getPaddleAttribution() {
  const stored = getStoredAttribution()
  if (!stored) return null
  return {
    ...stored.lastTouch,
    firstSource: stored.firstTouch.source,
    firstMedium: stored.firstTouch.medium,
    firstCampaign: stored.firstTouch.campaign,
    firstReferrer: stored.firstTouch.referrer,
    firstLandingPath: stored.firstTouch.landingPath,
  }
}
