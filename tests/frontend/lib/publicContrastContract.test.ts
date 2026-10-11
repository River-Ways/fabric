import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

// WCAG 2 AA regression guard for public-surface accent color.
//
// The cookie-consent "Accept All" button and its "Learn more" link used
// #1B6FE0 on white. For the 12px banner button that resolves to 3.6:1 and for
// the 14px link 4.05:1 — both below the 4.5:1 minimum for normal text, which
// axe flagged as a serious violation on the live login surface. #155BB4 is the
// sanctioned constitution token and measures 6.59:1.
const channel = (c: number) => {
  const s = c / 255
  return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4
}
const luminance = (hex: string) => {
  const h = hex.replace('#', '')
  const [r, g, b] = [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16))
  return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
}
const contrastOnWhite = (hex: string) => {
  const l = luminance(hex)
  return (Math.max(l, 1) + 0.05) / (Math.min(l, 1) + 0.05)
}

describe('public-surface accent contrast contract', () => {
  it('the sanctioned public accent meets WCAG AA on white', () => {
    expect(contrastOnWhite('#155BB4')).toBeGreaterThanOrEqual(4.5)
  })

  it('does not use the sub-AA accent on the cookie banner or 404', () => {
    for (const file of ['src/components/CookieConsent.tsx', 'src/pages/NotFound.tsx']) {
      expect(fs.readFileSync(file, 'utf8')).not.toContain('#1B6FE0')
    }
  })
})
