import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('Avenize first-arrival identity', () => {
  it('renders the supplied master mark and loads its stylesheet before app boot', () => {
    const html = read('index.html')
    expect(html).toContain('<link rel="stylesheet" href="/avenize-bootstrap.css" />')
    expect(html).toContain('class="av-boot-splash"')
    expect(html).toContain('src="/brand/avenize-master-mark.png"')
    expect(html).toContain('Business, in sync.')
    expect(html).toContain('Avenize, Business in sync, business operating system')
    expect(html.toLowerCase()).not.toContain('the avenue for business')
    expect(html).toContain('<script src="/brand-arrival.js" defer></script>')
  })

  it('keeps arrival behavior external and compatible with a same-origin CSP', () => {
    const html = read('index.html')
    const controller = read('public/brand-arrival.js')
    expect(controller).toContain("localStorage.getItem(seenKey)")
    expect(controller).toContain("localStorage.setItem(seenKey, '1')")
    expect(controller).toContain("prefers-reduced-motion: reduce")
    expect(html).not.toMatch(/<script>[^<]*brand-arrival/i)
  })

  it('uses restrained Intersection Reverb and respects reduced motion', () => {
    const css = read('public/avenize-bootstrap.css')
    expect(css).toContain('av-intersection-reverb')
    expect(css).toContain('av-intersection-cut')
    expect(css).toContain('av-intersection-point')
    expect(css).toContain('1.25s')
    expect(css).toContain('@media (prefers-reduced-motion: reduce)')
    expect(css).not.toContain('width: 100%; height: 100%;')
  })

  it('keeps ordinary route loading on contextual skeletons, not the full-screen arrival', () => {
    const app = read('src/App.tsx')
    const loader = app.slice(app.indexOf('function PageLoader'), app.indexOf('function PageLoader') + 500)
    expect(loader).toContain('<PageSkeleton />')
    expect(loader).not.toContain('av-boot-splash')
    expect(loader).not.toContain('min-h-screen')
  })
})
