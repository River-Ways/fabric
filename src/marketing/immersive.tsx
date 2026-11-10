import { StrictMode, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { createRoot } from 'react-dom/client'
import { configure, define } from '@surdeddd/liquidglass/element'
import AvenizeLiquidMark from '../components/AvenizeLiquidMark'
import AvenizeShaderField from '../components/AvenizeShaderField'

const mountRoot = document.getElementById('avenize-immersive-root')
const shaderTarget = document.getElementById('avenize-shader-root')
const markTargets = Array.from(
  document.querySelectorAll<HTMLElement>('[data-avenize-liquid-mark]'),
)

if (mountRoot) {
  const portals: ReactNode[] = []
  if (shaderTarget) {
    portals.push(createPortal(<AvenizeShaderField />, shaderTarget, 'hero-shader'))
  }
  markTargets.forEach((target, index) => {
    const size = Number(target.dataset.size) || 24
    portals.push(
      createPortal(<AvenizeLiquidMark size={size} />, target, `liquid-mark-${index}`),
    )
  })
  createRoot(mountRoot, { identifierPrefix: 'avenize-marketing' }).render(
    <StrictMode>{portals}</StrictMode>,
  )
}

try {
  configure({ overlayZIndex: 20 })
  define()
  document.querySelectorAll('liquid-glass').forEach((surface) => {
    surface.addEventListener('liquid-glass:backendchange', (event) => {
      const backend = (event as CustomEvent<string>).detail
      if (backend) (surface as HTMLElement).dataset.backend = backend
    })
  })
} catch {
  document.documentElement.dataset.liquidGlass = 'fallback'
}

const map = document.getElementById('relationship-map')
const mapScene = document.getElementById('avenize-3d-root')
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)')

if (map && mapScene && !reducedMotion.matches) {
  const mountScene = async () => {
    try {
      const { default: AvenizeBusinessConstellation } = await import(
        '../components/AvenizeBusinessConstellation'
      )
      createRoot(mapScene, { identifierPrefix: 'avenize-constellation' }).render(
        <StrictMode>
          <AvenizeBusinessConstellation />
        </StrictMode>,
      )
    } catch {
      mapScene.dataset.fallback = 'true'
    }
  }

  if ('IntersectionObserver' in window) {
    const observer = new IntersectionObserver(
      (entries) => {
        if (entries.some((entry) => entry.isIntersecting)) {
          observer.disconnect()
          void mountScene()
        }
      },
      { rootMargin: '140px 0px' },
    )
    observer.observe(map)
  } else {
    void mountScene()
  }
}

const insights: Record<string, [string, string]> = {
  customer: [
    'Every relationship has a next step.',
    'Keep customer context connected to the work, ownership and outcome that follow.',
  ],
  work: [
    'Projects reveal their dependencies.',
    'Connect milestones, blockers and owners without losing the customer context.',
  ],
  people: [
    'Accountability travels with the work.',
    'Make clear who owns an action, who can approve it and what happens next.',
  ],
  money: [
    'Financial impact stays connected.',
    'Relate invoices and commitments to the work and decisions behind them.',
  ],
}

const buttons = Array.from(
  document.querySelectorAll<HTMLButtonElement>('.relationship-node'),
)

buttons.forEach((button) => {
  button.addEventListener('click', () => {
    const key = button.dataset.topic
    const insight = key ? insights[key] : undefined
    if (!key || !insight) return

    buttons.forEach((item) => {
      const selected = item === button
      item.classList.toggle('is-selected', selected)
      item.setAttribute('aria-pressed', String(selected))
    })

    const title = document.getElementById('insight-title')
    const copy = document.getElementById('insight-copy')
    if (title) title.textContent = insight[0]
    if (copy) copy.textContent = insight[1]

    window.dispatchEvent(new CustomEvent('avenize:map-select', { detail: key }))
  })
})
