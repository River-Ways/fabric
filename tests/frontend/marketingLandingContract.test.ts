import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const landingPath = resolve(process.cwd(), 'src/pages/LandingCanonical.tsx')
const motionPath = resolve(process.cwd(), 'src/styles/avenize-homepage-excellence.css')

describe('marketing landing excellence contract', () => {
  const landing = readFileSync(landingPath, 'utf8')
  const motion = readFileSync(motionPath, 'utf8')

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

  it('uses the canonical lowercase text-only brand lockup and public tagline', () => {
    expect(landing).toContain('className="av-home-nav__brand-name">avenize</span>')
    expect(landing).toContain('Your business, in clear view')
    expect(landing).not.toContain('>AVENIZE</span>')
    expect(landing).not.toContain('The Home of Human Progress')
  })

  it('keeps JSX markup free of literal escaped line breaks', () => {
    expect(landing).not.toContain('\\\\n          <div className="av-business-map"')
  })

  it('labels illustrative business data and avoids implying live customer activity', () => {
    expect(landing).toContain('Illustrative product view')
    expect(landing).toContain('Illustrative example only.')
    expect(landing).toContain('not Avenize customers or measured business results')
    expect(landing).toContain('Your business, in clear view')
    expect(landing).not.toContain('Live operating system')
  })

  it('keeps the mobile navigation keyboard-addressable', () => {
    expect(landing).toContain('aria-label={open ? \'Close navigation\' : \'Open navigation\'}')
    expect(landing).toContain('aria-expanded={open}')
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
})
