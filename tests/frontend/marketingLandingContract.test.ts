import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const landingPath = resolve(process.cwd(), 'src/pages/LandingCanonical.tsx')
const motionPath = resolve(process.cwd(), 'src/styles/avenize-homepage-excellence.css')
const discoveryPath = resolve(process.cwd(), 'public/discovery.css')

describe('marketing landing excellence contract', () => {
  const landing = readFileSync(landingPath, 'utf8')
  const motion = readFileSync(motionPath, 'utf8')
  const discovery = readFileSync(discoveryPath, 'utf8')

  it('keeps the primary acquisition path explicit', () => {
    expect(landing).toContain('to="/signup"')
    expect(landing).toContain('to="/pricing"')
    expect(landing).toContain('Start with Avenize')
  })

  it('owns the Business Operating System category above the fold', () => {
    expect(landing).toContain('The Business Operating System')
    expect(landing).toContain('Your business is connected.')
    expect(landing).toContain('One operating picture.')
    expect(landing).toContain('The business in motion')
  })

  it('implements the perspective loop as an interactive surface', () => {
    expect(landing).toContain('See')
    expect(landing).toContain('Understand')
    expect(landing).toContain('Decide')
    expect(landing).toContain('Act')
    expect(landing).toContain('Learn')
    expect(landing).toContain('Improve')
    expect(landing).toContain('role="tablist"')
    expect(landing).toContain('aria-live="polite"')
  })

  it('ships purposeful motion with reduced-motion parity', () => {
    expect(motion).toContain('.av-home-reveal')
    expect(motion).toContain('.av-map-path')
    expect(motion).toContain('prefers-reduced-motion:reduce')
  })

  it('supports complete keyboard navigation and semantic relationships for perspective tabs', () => {
    expect(landing).toContain("event.key === 'ArrowRight'")
    expect(landing).toContain("event.key === 'ArrowLeft'")
    expect(landing).toContain("event.key === 'Home'")
    expect(landing).toContain("event.key === 'End'")
    expect(landing).toContain('aria-controls="perspective-panel"')
    expect(landing).toContain('aria-labelledby={`perspective-tab-${perspective}`}')
    expect(landing).toContain('tabIndex={perspective === index ? 0 : -1}')
  })

  it('keeps perspective labels visible on narrow screens', () => {
    expect(motion).toContain('.av-perspective-tabs{display:flex;flex-direction:row')
    expect(motion).toContain('.av-perspective-tab__label{display:inline}')
  })

  it('neutralizes ambient motion under reduced motion', () => {
    const reduceBlock = motion.slice(motion.indexOf('@media(prefers-reduced-motion:reduce)'))
    expect(reduceBlock).toContain('.av-business-stage__halo')
    expect(reduceBlock).toContain('animation:none!important')
  })

  it('keeps every static marketing subpage legible in system dark mode', () => {
    expect(discovery).toContain('@media (prefers-color-scheme: dark)')
    expect(discovery).toContain('body:not(.avenize-home)')
    expect(discovery).toContain('--av-public-paper: #111719')
    expect(discovery).toContain('--av-public-accent: #D7FB69')
    expect(discovery).toContain('body:not(.avenize-home) .card')
    expect(discovery).toContain('color: var(--av-public-on-accent) !important')
  })

  it('keeps the mobile navigation keyboard-addressable', () => {
    expect(landing).toContain('aria-label={open ? \'Close navigation\' : \'Open navigation\'}')
    expect(landing).toContain('aria-expanded={open}')
  })

  it('keeps the business map abstract and free of fabricated customer outcomes', () => {
    // The current canonical map uses category-level relationships, not a
    // named customer or sample financial result that could be mistaken for data.
    expect(landing).toContain('className="av-business-stage"')
    expect(landing).toContain('aria-label="Avenize connects the business"')
    expect(landing).not.toContain('Acme Industries')
    expect(landing).not.toContain('Northstar Consulting')
    expect(landing).not.toContain('₦2.4m')
  })
})


describe('calm homepage design refinement', () => {
  const landing = readFileSync(landingPath, 'utf8')
  const motion = readFileSync(motionPath, 'utf8')

  it('keeps the homepage hero restrained and responsive', () => {
    expect(motion).toContain('Godly-inspired refinement: quieter hierarchy')
    expect(motion).toContain('min-height: min(820px, 92svh)')
    expect(motion).toContain('font-size: clamp(3.1rem, 6.2vw, 6.25rem)')
    expect(motion).toContain('@media (max-width: 767px)')
  })

  it('preserves reduced-motion support for the refined hero', () => {
    expect(motion).toContain('@media (prefers-reduced-motion: reduce)')
    expect(motion).toContain('.av-home-excellence .av-business-core')
    expect(motion).toContain('animation: none !important')
  })

  it('preserves signup and pricing paths while refining visuals', () => {
    expect(landing).toContain('to="/signup"')
    expect(landing).toContain('to="/pricing"')
    expect(landing).toContain('to="/login"')
  })

  it('stacks the static marketing hero at tablet widths without horizontal overflow', () => {
    expect(discovery).toContain('@media (max-width: 900px)')
    expect(discovery).toContain('.avenize-home .home-hero-grid { grid-template-columns: minmax(0, 1fr);')
    expect(discovery).toContain('max-width: 640px')
    expect(discovery).toContain('min-width: 0')
    expect(discovery).toContain('@media (max-width: 620px)')
  })
})

describe('static marketing responsive safety', () => {
  const discovery = readFileSync(discoveryPath, 'utf8')

  it('stacks the hero product preview before tablet widths can squeeze the two-column layout', () => {
    expect(discovery).toContain('@media(max-width:1024px){.avenize-home .home-hero-grid{grid-template-columns:minmax(0,1fr);min-height:0}.avenize-home .home-product{max-width:640px;width:100%;margin:0 auto}}')
  })
})
