import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const root = process.cwd()
const html = readFileSync(resolve(root, 'public/marketing/index.html'), 'utf8')
const css = readFileSync(resolve(root, 'public/discovery.css'), 'utf8')
const script = readFileSync(resolve(root, 'public/marketing/homepage.js'), 'utf8')
const shell = readFileSync(resolve(root, 'scripts/normalize-marketing-shells.mjs'), 'utf8')

describe('public marketing homepage navigation and CSP contract', () => {
  it('uses the canonical v5 mark and lowercase wordmark on marketing surfaces', () => {
    expect(html).toContain('/brand/avenize-mark-mono.svg')
    expect(html).toContain('Business, in sync.')
    expect(html).toContain('<span>avenize<small>Business, in sync.</small></span>')
    expect(html).not.toContain('brand-symbol">A</span>')
    expect(shell).toContain('/brand/avenize-mark.svg')
    expect(shell).toContain('site-brand-wordmark">avenize')
    expect(shell).toContain('Business, in sync.')
  })

  it('normalizes all static marketing pages to an accessible mobile menu', () => {
    expect(shell).toContain('class="site-nav-toggle"')
    expect(shell).toContain('aria-controls="site-primary-navigation"')
    expect(shell).toContain('id="site-primary-navigation"')
    expect(shell).toContain('/marketing/homepage.js')
  })

  it('loads homepage interaction code as a same-origin external script', () => {
    expect(html).toContain('<script src="/marketing/homepage.js" defer></script>')
    expect(html).not.toContain('<script>\n(function(){')
    expect(script).toContain("setupNavigation('.home-nav-toggle', '#home-primary-navigation')")
    expect(script).toContain("setupNavigation('.site-nav-toggle', '#site-primary-navigation')")
  })

  it('provides a labelled, stateful mobile navigation control', () => {
    expect(html).toContain('aria-controls="home-primary-navigation"')
    expect(html).toContain('aria-expanded="false"')
    expect(html).toContain('aria-label="Open navigation"')
    expect(html).toContain('id="home-primary-navigation"')
    expect(script).toContain("toggle.setAttribute('aria-expanded', String(!isOpen))")
    expect(script).toContain("toggle.setAttribute('aria-label', isOpen ? 'Open navigation' : 'Close navigation')")
  })

  it('keeps mobile navigation links visible when expanded and keyboard dismissible', () => {
    expect(css).toContain('.avenize-home .home-nav .navlinks.is-open { display: flex; }')
    expect(css).toContain('min-height: 44px')
    expect(css).toContain('focus-visible')
    expect(script).toContain("event.key === 'Escape'")
    expect(script).toContain("closeNavigation({ restoreFocus: true })")
  })

  it('preserves the interactive business relationship map without inline JavaScript', () => {
    expect(html).toContain('class="relationship-node node-customer')
    expect(html).toContain('id="insight-title"')
    expect(script).toContain("document.querySelectorAll('.relationship-node')")
    expect(script).toContain("item.setAttribute('aria-pressed', String(selected))")
    expect(script).toContain("insightTitle.textContent = selectedTopic[0]")
  })
})
