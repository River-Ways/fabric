import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('Avenize marketing visual system', () => {
  it('uses a real collaboration photograph with the glass business interface', () => {
    const html = read('public/marketing/index.html')
    const css = read('public/discovery.css')
    expect(html).toContain('src="/marketing/hero-team.webp"')
    expect(html).toContain('class="home-hero-visual"')
    expect(html).toContain('alt="Colleagues collaborating over a shared business workspace"')
    expect(css).toContain('.avenize-home .home-hero-visual .home-product')
    expect(css).toContain('backdrop-filter: blur(24px) saturate(130%)')
  })

  it('uses the supplied four-part master artwork at the center of the relationship map', () => {
    const html = read('public/marketing/index.html')
    const monochromeMark = read('public/brand/avenize-mark-mono.svg')

    expect(html).toContain('<span class="center-mark"><img src="/brand/avenize-mark-mono.svg"')
    expect(monochromeMark).toContain('<image href="/brand/avenize-master-mark.png"')
    expect(monochromeMark).toContain('preserveAspectRatio="xMidYMid meet"')
    expect(monochromeMark).not.toContain('<path')
    expect(html).toContain('Business, in sync.')
  })

  it('uses clear category labels instead of generic engineer-style glyphs', () => {
    const html = read('public/marketing/index.html')
    expect(html).toContain('class="metric-icon metric-customer">CRM</span>')
    expect(html).toContain('class="metric-icon metric-money">FIN</span>')
    expect(html).toContain('class="module-icon">OPS</span>')
    expect(html).not.toMatch(/class="(?:metric-icon|node-symbol|module-icon|role-symbol)">[↗↳◎₦◈▦⌁]<\/span>/)
  })

  it('keeps interface motion restrained and respects reduced motion', () => {
    const css = read('public/discovery.css')
    expect(css).toContain('prefers-reduced-motion: reduce')
    expect(css).toContain('home-hero-visual')
  })

  it('preserves public pricing currency and billing choices through the app handoff', () => {
    const html = read('public/pricing/index.html')
    const script = read('public/pricing/pricing.js')
    expect(html).toContain('data-currency="NGN"')
    expect(html).toContain('data-currency="USD"')
    expect(html).toContain('data-billing="monthly"')
    expect(html).toContain('data-billing="yearly"')
    expect(script).toContain('new URLSearchParams(window.location.search)')
    expect(script).toContain('window.history.replaceState')
    expect(script).toContain('https://app.avenize.com/pricing?currency=')
  })
})
