import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

// The public marketing pages share one stylesheet, so a footer colour change
// reaches 38 pages at once. This pins the contrast ratio instead of trusting a
// future edit: the copyright line was 2.4:1 (colour at 70% opacity) on the
// footer background, below the 4.5:1 AA threshold for 12px text.

const CSS = readFileSync(resolve(__dirname, '../../../public/discovery.css'), 'utf8')

function luminance(hex: string): number {
  const value = hex.replace('#', '')
  const channels = [0, 2, 4].map((offset) => parseInt(value.slice(offset, offset + 2), 16) / 255)
  const linear = channels.map((channel) =>
    channel <= 0.03928 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4,
  )
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
}

function contrast(foreground: string, background: string): number {
  const [high, low] = [luminance(foreground), luminance(background)].sort((a, b) => b - a)
  return (high + 0.05) / (low + 0.05)
}

function declaration(selector: string, property: string): string | null {
  const escaped = selector.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  const block = CSS.match(new RegExp(`${escaped}\\s*\\{([^}]*)\\}`))
  if (!block) return null
  const found = block[1].match(new RegExp(`(?:^|;)\\s*${property}\\s*:\\s*([^;]+)`))
  return found ? found[1].trim() : null
}

const FOOTER_BACKGROUND = declaration(':root', '--av-static-soft') ?? '#f2f5ef'

describe('public footer contrast', () => {
  it('renders the copyright line at AA contrast on the footer background', () => {
    const colour = declaration('.site-footer small', 'color')
    expect(colour, '.site-footer small must declare a colour').toMatch(/^#[0-9a-f]{6}$/i)
    expect(contrast(colour!, FOOTER_BACKGROUND)).toBeGreaterThanOrEqual(4.5)
  })

  it('does not reduce the copyright line with opacity', () => {
    const opacity = declaration('.site-footer-inner>small', 'opacity')
    if (opacity !== null) expect(Number(opacity)).toBe(1)
  })

  it('renders footer navigation links at AA contrast', () => {
    const colour = declaration('.site-footer nav a', 'color')
    expect(colour, '.site-footer nav a must declare a colour').toMatch(/^#[0-9a-f]{6}$/i)
    expect(contrast(colour!, FOOTER_BACKGROUND)).toBeGreaterThanOrEqual(4.5)
  })
})
