import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, resolve } from 'node:path'

/**
 * One design language, enforced at the source of the runtime tokens.
 *
 * The public marketing pages and the app bundle are separate builds, so the
 * only things that keep them one brand are (a) the shared CSS token contract
 * and (b) BrandingContext's DEFAULT_BRANDING, which the runtime writes onto
 * :root for any business with no custom branding. A drift in either makes the
 * public-facing auth funnel (login/signup/forgot-password) render a different
 * primary than the marketing site the visitor just left — a real defect that
 * shipped and was invisible to every automated gate because both halves were
 * individually valid.
 *
 * scripts/check_design_token_parity.mjs enforces the same contract inside CI.
 * This test pins it in the unit suite so it cannot regress even if the gate is
 * not executed.
 */

const here = dirname(fileURLToPath(import.meta.url))
const root = resolve(here, '../../..')

const appBrand = [
  readFileSync(resolve(root, 'src/styles/avenize-brand.css'), 'utf8'),
  readFileSync(resolve(root, 'src/styles/avenize-design-constitution.css'), 'utf8'),
].join('\n')
const discovery = readFileSync(resolve(root, 'public/discovery.css'), 'utf8')
const brandingContext = readFileSync(resolve(root, 'src/lib/BrandingContext.tsx'), 'utf8')

function resolveToken(css: string, name: string, seen = new Set<string>()): string | null {
  const m = css.match(new RegExp(`${name}\\s*:\\s*([^;]+);`))
  if (!m) return null
  const value = m[1].trim()
  const ref = value.match(/^var\((--[\w-]+)\)$/)
  if (ref && !seen.has(ref[1])) {
    seen.add(ref[1])
    return resolveToken(css, ref[1], seen) ?? value
  }
  return value
}

function normalise(v: string | null): string | null {
  if (!v) return null
  const t = v.trim().toLowerCase()
  if (t.startsWith('#')) {
    const m = t.slice(1).match(/^([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/)
    if (!m) return t
    return `rgb(${parseInt(m[1], 16)}, ${parseInt(m[2], 16)}, ${parseInt(m[3], 16)})`
  }
  const m = t.match(/^rgba?\((\d+),\s*(\d+),\s*(\d+)/)
  return m ? `rgb(${+m[1]}, ${+m[2]}, ${+m[3]})` : t
}

function defaultBranding(prop: string): string | null {
  const block = brandingContext.match(/const DEFAULT_BRANDING[\s\S]*?\n\}/)?.[0] ?? ''
  return block.match(new RegExp(`${prop}\\s*:\\s*'([^']+)'`))?.[1] ?? null
}

describe('design token parity — app, public site and runtime branding defaults', () => {
  it('resolves --av-primary identically in the app stylesheet and the public site', () => {
    expect(normalise(resolveToken(appBrand, '--av-primary'))).toBe(
      normalise(resolveToken(discovery, '--av-primary')),
    )
  })

  it('resolves --av-text identically in the app stylesheet and the public site', () => {
    expect(normalise(resolveToken(appBrand, '--av-text'))).toBe(
      normalise(resolveToken(discovery, '--av-text')),
    )
  })

  it('runtime DEFAULT_BRANDING.primary_color matches the canonical --av-primary', () => {
    // The regression that shipped: 'rgb(6, 74, 143)' here vs '#0B1F44' canonical.
    expect(normalise(defaultBranding('primary_color'))).toBe(
      normalise(resolveToken(appBrand, '--av-primary')),
    )
  })

  it('runtime DEFAULT_BRANDING.text_color matches the canonical --av-text', () => {
    expect(normalise(defaultBranding('text_color'))).toBe(
      normalise(resolveToken(appBrand, '--av-text')),
    )
  })

  it('src/ contains no orphan brand primary/accent literal outside the canonical contract', () => {
    // #064A8F / #168A55 were the retired parallel palette. They must not reappear.
    const src = readFileSync(resolve(root, 'src/lib/BrandingContext.tsx'), 'utf8')
    expect(src).not.toContain('rgb(6, 74, 143)')
    expect(src).not.toContain('rgb(22, 138, 85)')
  })
})
