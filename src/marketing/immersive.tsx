import { mountAvenizeLiquidMark } from '../components/AvenizeLiquidMark'
import { mountAvenizeShaderField } from '../components/AvenizeShaderField'

const cleanups: Array<() => void> = []
const shaderTarget = document.getElementById('avenize-shader-root')
if (shaderTarget) cleanups.push(mountAvenizeShaderField(shaderTarget))

const markTargets = Array.from(
  document.querySelectorAll<HTMLElement>('[data-avenize-liquid-mark]'),
)
markTargets.forEach((target) => {
  const size = Number(target.dataset.size) || 24
  cleanups.push(mountAvenizeLiquidMark(target, size))
})

if (document.querySelector('liquid-glass')) {
  void import('@surdeddd/liquidglass/element')
    .then(({ configure, define }) => {
      configure({ overlayZIndex: 20 })
      define()
    })
    .catch(() => {
      document.documentElement.dataset.liquidGlass = 'fallback'
    })
}

const map = document.getElementById('relationship-map')
const mapScene = document.getElementById('avenize-3d-root')
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)')
const supportsWebGL = (() => {
  if (reducedMotion.matches) return false
  try {
    const probe = document.createElement('canvas')
    const context = probe.getContext('webgl2') || probe.getContext('webgl')
    if (!context) return false
    context.getExtension('WEBGL_lose_context')?.loseContext()
    return true
  } catch {
    return false
  }
})()

if (map && mapScene && supportsWebGL) {
  const mountScene = async () => {
    try {
      const [{ default: AvenizeBusinessConstellation }, { createRoot }, React] =
        await Promise.all([
          import('../components/AvenizeBusinessConstellation'),
          import('react-dom/client'),
          import('react'),
        ])
      createRoot(mapScene, { identifierPrefix: 'avenize-constellation' }).render(
        React.createElement(AvenizeBusinessConstellation),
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
