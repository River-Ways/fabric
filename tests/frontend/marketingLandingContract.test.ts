import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const landingPath = resolve(process.cwd(), 'src/pages/LandingCanonical.tsx')
const stylesPath = resolve(process.cwd(), 'src/styles/avenize-design-constitution.css')

describe('marketing landing conversion contract', () => {
  const landing = readFileSync(landingPath, 'utf8')
  const styles = readFileSync(stylesPath, 'utf8')

  it('keeps the primary acquisition path explicit', () => {
    expect(landing).toContain('to="/signup"')
    expect(landing).toContain('to="/pricing"')
    expect(landing).toContain('Get started')
    expect(landing).toContain('See pricing')
  })

  it('keeps the public navigation readable and mobile-addressable', () => {
    expect(landing).toContain('av-marketing-nav')
    expect(landing).toContain('av-marketing-nav__link')
    expect(landing).toContain('av-marketing-mobile-menu')
    expect(landing).toContain('aria-label={open ? \'Close navigation\' : \'Open navigation\'}')
  })

  it('keeps the homepage on the light neutral visual contract', () => {
    expect(styles).toContain('.av-marketing-nav')
    expect(styles).toContain('nav.av-marketing-nav.fixed.top-0')
    expect(styles).toContain('background: rgba(255,255,255,.94) !important')
    expect(styles).not.toContain('background: rgba(11,11,11,.94) !important')
    expect(landing).not.toContain('BRAND.gradient')
  })
})
