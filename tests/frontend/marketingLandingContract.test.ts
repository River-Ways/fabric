import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const landingPath = resolve(process.cwd(), 'src/pages/LandingCanonical.tsx')
const motionPath = resolve(process.cwd(), 'src/styles/avenize-homepage-excellence.css')

describe('marketing landing excellence contract', () => {
  const landing = readFileSync(landingPath, 'utf8')
  const motion = readFileSync(motionPath, 'utf8')

  it('covers the customer problem and proof-led trust without fabricated metrics', () => {
    expect(landing).toContain('Your business is one. Your tools shouldn\'t pull it apart.')
    expect(landing).toContain('One connected workspace')
    expect(landing).toContain('Role-aware business context')
    expect(landing).not.toMatch(/\b\d+%\s+(of|faster|more|less)/i)
  })

  it('explains a practical three-step onboarding journey', () => {
    expect(landing).toContain('Create your workspace')
    expect(landing).toContain('Bring your team and work together')
    expect(landing).toContain('See what needs attention')
    expect(landing).toContain('id="how-it-works"')
  })

  it('answers common buying and trust questions accessibly', () => {
    expect(landing).toContain('aria-labelledby="faq-title"')
    expect(landing).toContain('<details')
    expect(landing).toContain('What is Avenize?')
    expect(landing).toContain('Can I control what my team members see?')
    expect(landing).toContain('Where can I see plans and pricing?')
  })

  it('keeps the primary acquisition path explicit', () => {
    expect(landing).toContain('to="/signup"')
    expect(landing).toContain('to="/pricing"')
    expect(landing).toContain('Start with Avenize')
  })

  it('owns the Business Operating System category above the fold', () => {
    expect(landing).toContain('The Avenue for Business')
    expect(landing).toContain('The Business Operating System')
    expect(landing).toContain('Your business is connected.')
    expect(landing).toContain('one operating picture')
    expect(landing).toContain('See the business in motion')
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
