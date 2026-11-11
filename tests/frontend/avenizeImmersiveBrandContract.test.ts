import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('Avenize immersive public identity contract', () => {
  const html = read('public/marketing/index.html')
  const styles = read('public/discovery.css')
  const shader = read('src/components/AvenizeShaderField.tsx')
  const liquidMark = read('src/components/AvenizeLiquidMark.tsx')
  const canonicalMark = read('src/components/AvenizeMark.tsx')
  const constellation = read('src/components/AvenizeBusinessConstellation.tsx')
  const entry = read('src/marketing/immersive.tsx')
  const constitution = read('src/styles/avenize-design-constitution.css')

  it('mounts the shader, liquid identity, glass surface and relationship scene on the real public homepage', () => {
    expect(html).toContain('id="avenize-shader-root"')
    expect(html).toContain('data-avenize-liquid-mark')
    expect(html).toContain('id="avenize-3d-root"')
    expect(html).toContain('<liquid-glass')
    expect(html).toContain('src="/marketing/immersive.js"')
    expect(html).toContain('aria-hidden="true"')
    expect(html).toContain('href="/experience"')
    expect(html).not.toContain('Acme Industries')
    expect(html).not.toContain('Northstar Consulting')
    expect(html).not.toContain('₦2.4m')
  })

  it('keeps the semantic map interactive when WebGL is unavailable', () => {
    expect(html).toContain('class="relationship-node')
    expect(html).toContain('aria-pressed="true"')
    expect(entry).toContain("window.dispatchEvent(new CustomEvent('avenize:map-select'")
    expect(entry).toContain("const supportsWebGL = (() => {")
    expect(entry).toContain("if (map && mapScene && supportsWebGL)")
    expect(constellation).toContain("if (reducedMotion) return null")
    expect(constellation).toContain('frameloop="demand"')
    expect(constellation).toContain("powerPreference: 'low-power'")
  })

  it('uses a real, low-power fragment shader with pointer response and lifecycle cleanup', () => {
    expect(shader).toContain('precision highp float')
    expect(shader).not.toContain("from 'react'")
    expect(liquidMark).not.toContain("from 'react'")
    expect(entry).not.toContain("from 'react'")
    expect(shader).toContain('u_pointer')
    expect(shader).toContain("window.addEventListener('pointermove', onPointerMove")
    expect(shader).toContain("window.removeEventListener('pointermove', onPointerMove")
    expect(shader).toContain('requestAnimationFrame')
    expect(shader).toContain('IntersectionObserver')
    expect(shader).toContain('ResizeObserver')
    expect(shader).toContain("powerPreference: 'low-power'")
    expect(shader).toContain('window.cancelAnimationFrame(frame)')
    expect(shader).toContain("canvas.dataset.shaderFallback = 'true'")
  })

  it('preserves the canonical Avenize mark and removes liquid motion for reduced-motion users', () => {
    expect(liquidMark).toContain("M7 18 32 4l25 14v7L32 11 7 25v-7Z")
    expect(liquidMark).toContain("M7 29 32 15l25 14v7L32 22 7 36v-7Z")
    expect(canonicalMark).toContain("M7 18 32 4l25 14v7L32 11 7 25v-7Z")
    expect(liquidMark).toContain('feDisplacementMap')
    expect(liquidMark).toContain("svg.style.filter = motion.matches ? 'none'")
    expect(liquidMark).toContain("motion.addEventListener('change', syncMotion)")
  })

  it('loads LiquidGlassJS progressively and retains a non-WebGL visual fallback', () => {
    expect(entry).toContain("import('@surdeddd/liquidglass/element')")
    expect(entry).toContain("import('react-dom/client')")
    expect(entry).toContain("import('react')")
    expect(entry).toContain("import('react')")
    expect(entry).not.toContain('createPortal')
    expect(entry).toContain("document.documentElement.dataset.liquidGlass = 'fallback'")
    expect(styles).toContain('liquid-glass.home-product-glass-surface:not(:defined)')
    expect(styles).toContain('.home-product-content{position:relative;z-index:22}')
    expect(styles).not.toContain('home-product{position:relative;isolation:isolate')
    expect(styles).toContain('@media(prefers-reduced-transparency:reduce)')
  })

  it('extends the liquid identity and connected scene to the honest product explorer', () => {
    const experience = read('src/pages/Experience.tsx')
    const experienceStyles = read('src/styles/avenize-experience.css')
    expect(experience).toContain('mountAvenizeLiquidMark')
    expect(experience).toContain('mountAvenizeShaderField')
    expect(experience).toContain('data-avenize-scene="experience"')
    expect(experience).toContain("prefers-reduced-motion: reduce")
    expect(experience).toContain("new CustomEvent('avenize:map-select'")
    expect(experienceStyles).toContain('.av-exp-hero__visual')
    expect(experienceStyles).toContain('@media (forced-colors: active)')
    expect(experience).toContain('No demo data')
    expect(experience).not.toContain('Acme Industries')
    expect(experience).not.toContain('Northstar Consulting')
  })

  it('keeps shared app-shell CSS selectors valid under the production CSS minifier', () => {
    expect(constitution).toContain('[class~="rounded-[2rem]"]')
    expect(constitution).not.toContain('.rounded-[2rem]')
    expect(constitution).not.toContain('md\\\\:hidden')
  })

  it('keeps authenticated app surfaces aligned to the selected light or dark brand theme', () => {
    expect(constitution).toContain('--av-design-bg: var(--av-home-bg, #fbfcfe)')
    expect(constitution).toContain('--av-design-surface: var(--av-surface, #ffffff)')
    expect(constitution).toContain('--av-design-text: var(--av-text, #202124)')
    expect(constitution).toContain('--av-design-line: var(--av-border, #e4e8ef)')
    expect(constitution).toContain('background: var(--av-glass-bg-strong, var(--av-design-surface)) !important')
    expect(constitution).toContain('background: var(--av-primary) !important')
    expect(constitution).toContain('color: var(--av-on-primary, var(--av-surface)) !important')
    expect(constitution).toContain('[class~="text-black"]')
    expect(constitution).toContain('[class~="text-black/60"]')
    expect(constitution).toContain('[class~="border-black/[0.06]"]')
    expect(constitution).not.toContain('background: rgba(255,255,255,.96) !important')
    expect(constitution).toContain('[data-avenize-surface="public"] [class~="bg-white"]')
    expect(constitution).toContain('[data-avenize-surface="public"] [class*="text-black/"]')
    expect(constitution).toContain('[data-avenize-surface="public"] [class*="border-black/"]')
  })

  it('renders component icons and guides empty team and payroll setup', () => {
    const emptyState = read('src/components/EmptyState.tsx')
    const people = read('src/pages/People.tsx')
    const payroll = read('src/pages/Payroll.tsx')
    expect(emptyState).toContain('isValidElement(icon)')
    expect(people).toContain('Your team starts here')
    expect(people).toContain('Invite your team')
    expect(people).toContain('No team members match these filters')
    expect(payroll).toContain('No payroll runs yet')
    expect(payroll).toContain('New payroll run')
    expect(payroll).toContain('Start your first payroll run')
    expect(payroll).toContain('loading ? (')
    expect(payroll).toContain('Loading payroll runs')
    expect(payroll).toContain('divide-y divide-[var(--av-border)]')
  })

  it('makes empty states actionable and loading states informative without fake progress', () => {
    const state = read('src/components/AvenizeState.tsx')
    expect(state).toContain('A clear space to begin')
    expect(state).toContain('Start with one useful action')
    expect(state).toContain('We’re bringing the latest information into view')
    expect(state).toContain('av-state-loading-preview')
    expect(state).toContain('aria-hidden="true"')
    expect(state).not.toMatch(/\b(progress|percent|percentage)\s*[:=]/i)
    expect(constitution).toContain('.av-state-loading-line')
    expect(constitution).toContain('@media (prefers-reduced-motion: reduce)')
    expect(constitution).toContain('@media (forced-colors: active)')
  })

  it('keeps empty and first-use state panels on a theme-aware surface', () => {
    expect(constitution).toContain('.av-state {')
    expect(constitution).toContain('background-color: var(--av-design-surface)')
    expect(constitution).toContain('border: 1px solid var(--av-design-line)')
    expect(constitution).toContain('border-radius: var(--av-design-radius-xl)')
    expect(constitution).toContain('--av-design-surface: var(--av-surface, #ffffff)')
    expect(constitution).toContain('--av-design-text: var(--av-text, #202124)')
  })

  it('keeps executable JavaScript external for the public-page CSP', () => {
    const scripts = [...html.matchAll(/<script\b([^>]*)>/gi)].map((match) => match[1] ?? '')
    const inlineExecutable = scripts.filter(
      (attributes) =>
        !/\bsrc\s*=/.test(attributes) && !/application\/ld\+json/i.test(attributes),
    )
    expect(inlineExecutable).toHaveLength(0)
  })
})
