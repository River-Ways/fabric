import { useEffect } from 'react'
import { useLocation } from 'react-router-dom'
import Lenis from 'lenis'
import gsap from 'gsap'
import { ScrollTrigger } from 'gsap/ScrollTrigger'

gsap.registerPlugin(ScrollTrigger)

const PUBLIC_PATHS = new Set(['/', '/pricing', '/contact', '/help', '/privacy', '/terms', '/cookies'])

function motionSeconds(token: string, fallbackSeconds: number): number {
  const raw = getComputedStyle(document.documentElement).getPropertyValue(token).trim()
  const match = raw.match(/^([0-9]*\.?[0-9]+)(ms|s)$/)
  if (!match) return fallbackSeconds
  const value = Number(match[1])
  return match[2] === 'ms' ? value / 1000 : value
}

function standardEase(progress: number): number {
  const raw = getComputedStyle(document.documentElement).getPropertyValue('--av-ease-standard')
  const match = raw.match(/cubic-bezier\(\s*([\d.-]+)\s*,\s*([\d.-]+)\s*,\s*([\d.-]+)\s*,\s*([\d.-]+)\s*\)/)
  if (!match) return progress

  const [, x1s, y1s, x2s, y2s] = match
  const [x1, y1, x2, y2] = [x1s, y1s, x2s, y2s].map(Number)
  const curve = (t: number, a: number, b: number) =>
    3 * (1 - t) ** 2 * t * a + 3 * (1 - t) * t ** 2 * b + t ** 3

  // Invert the token's x curve, then evaluate its y curve.
  let low = 0
  let high = 1
  for (let i = 0; i < 14; i += 1) {
    const t = (low + high) / 2
    if (curve(t, x1, x2) < progress) low = t
    else high = t
  }
  return curve((low + high) / 2, y1, y2)
}

export default function PremiumMotion() {
  const location = useLocation()

  useEffect(() => {
    const preference = window.matchMedia('(prefers-reduced-motion: reduce)')
    let lenis: Lenis | null = null
    let frame = 0

    const stop = () => {
      if (frame) cancelAnimationFrame(frame)
      frame = 0
      lenis?.destroy()
      lenis = null
    }

    const start = () => {
      stop()
      if (preference.matches || PUBLIC_PATHS.has(location.pathname) || location.pathname.startsWith('/landing')) return

      lenis = new Lenis({ duration: motionSeconds('--av-motion-scroll', 1.05), smoothWheel: true, syncTouch: false })
      const tick = (time: number) => {
        lenis?.raf(time)
        ScrollTrigger.update()
        frame = requestAnimationFrame(tick)
      }
      frame = requestAnimationFrame(tick)
    }

    start()
    preference.addEventListener('change', start)
    return () => {
      preference.removeEventListener('change', start)
      stop()
    }
  }, [location.pathname])

  useEffect(() => {
    const preference = window.matchMedia('(prefers-reduced-motion: reduce)')
    let context: gsap.Context | undefined
    let removeInteractions: Array<() => void> = []

    const disposeMotion = () => {
      removeInteractions.forEach((remove) => remove())
      removeInteractions = []
      context?.revert()
      context = undefined
    }

    const applyMotionPreference = () => {
      disposeMotion()
      if (preference.matches || PUBLIC_PATHS.has(location.pathname) || location.pathname.startsWith('/landing')) return

      context = gsap.context(() => {
        const root = document.querySelector('#root')
        if (root) {
          gsap.fromTo(root, { opacity: 0.96 }, {
            opacity: 1,
            duration: motionSeconds('--av-motion-structural', 0.28),
            ease: standardEase,
            overwrite: true,
          })
        }

        // Route entry remains a state marker; the shared stylesheet owns its
        // presentation so reduced-motion and responsive rules stay centralized.
        document.querySelectorAll<HTMLElement>('main, [role="main"]').forEach((surface) => {
          surface.classList.remove('av-route-enter')
          void surface.offsetWidth
          surface.classList.add('av-route-enter')
        })

        gsap.utils.toArray<HTMLElement>('[data-premium-reveal]').forEach((element, index) => {
          if (element.dataset.premiumAnimated === 'true') return
          element.dataset.premiumAnimated = 'true'
          gsap.fromTo(element, { y: 18, opacity: 0 }, {
            y: 0,
            opacity: 1,
            duration: motionSeconds('--av-motion-emphasis', 0.36),
            delay: Math.min(index * 0.035, 0.28),
            ease: standardEase,
            scrollTrigger: { trigger: element, start: 'top 88%', once: true },
          })
        })

        gsap.utils.toArray<HTMLElement>('[data-premium-card]').forEach((element) => {
          if (element.dataset.premiumCardBound === 'true') return
          element.dataset.premiumCardBound = 'true'
          const enter = () => gsap.to(element, {
            y: -5,
            scale: 1.008,
            duration: motionSeconds('--av-motion-interaction', 0.2),
            ease: standardEase,
          })
          const leave = () => gsap.to(element, {
            y: 0,
            scale: 1,
            duration: motionSeconds('--av-motion-interaction', 0.2),
            ease: standardEase,
          })
          element.addEventListener('mouseenter', enter)
          element.addEventListener('mouseleave', leave)
          element.addEventListener('focusin', enter)
          element.addEventListener('focusout', leave)
          removeInteractions.push(() => {
            element.removeEventListener('mouseenter', enter)
            element.removeEventListener('mouseleave', leave)
            element.removeEventListener('focusin', enter)
            element.removeEventListener('focusout', leave)
            delete element.dataset.premiumCardBound
          })
        })
      })
    }

    applyMotionPreference()
    preference.addEventListener('change', applyMotionPreference)
    return () => {
      preference.removeEventListener('change', applyMotionPreference)
      disposeMotion()
    }
  }, [location.pathname, location.search])

  return null
}
