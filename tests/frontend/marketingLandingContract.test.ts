import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const landingPath = resolve(process.cwd(), 'src/pages/LandingEnhanced.tsx')
const stylesPath = resolve(process.cwd(), 'src/styles/avenize-landing-quality.css')

describe('marketing landing conversion contract', () => {
  const landing = readFileSync(landingPath, 'utf8')
  const styles = readFileSync(stylesPath, 'utf8')

  it('keeps the primary acquisition path explicit', () => {
    expect(landing).toContain('to="/signup"')
    expect(landing).toContain('to="/pricing"')
    expect(landing).toContain('Paid plans for growing businesses')
    expect(landing).toContain('NGN and USD billing')
  })

  it('keeps the public navigation readable and mobile-addressable', () => {
    expect(landing).toContain('av-marketing-nav')
    expect(landing).toContain('av-marketing-nav__link')
    expect(landing).toContain('av-marketing-mobile-menu')
    expect(landing).toContain('aria-label="Toggle navigation"')
  })

  it('keeps the homepage on the light neutral visual contract', () => {
    expect(styles).toContain('.av-marketing-nav')
    expect(styles).toContain('background: rgba(255, 255, 255, 0.88)')
    expect(landing).not.toContain('BRAND.gradient')
  })
})
