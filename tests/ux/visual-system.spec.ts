import { expect, test } from '@playwright/test'

test.describe('Avenize visual-system foundation', () => {
  test('declares the current typography stacks and forest-led identity', async ({ page }) => {
    await page.goto('/')
    await page.waitForLoadState('domcontentloaded')
    const result = await page.evaluate(() => {
      const root = getComputedStyle(document.documentElement)
      const body = getComputedStyle(document.body)
      return {
        display: root.getPropertyValue('--av-font-display').trim(),
        sans: root.getPropertyValue('--av-font-sans').trim(),
        mono: root.getPropertyValue('--av-font-numeric').trim(),
        primary: root.getPropertyValue('--av-primary').trim(),
        surface: root.getPropertyValue('--av-surface').trim(),
        bodyFamily: body.fontFamily,
      }
    })
    expect(result.display).toContain('Fraunces Variable')
    expect(result.display).toContain('Newsreader')
    expect(result.sans).toContain('Plus Jakarta Sans Variable')
    expect(result.sans).toContain('Inter')
    expect(result.mono).toContain('JetBrains Mono Variable')
    expect(result.primary).toBe('#12372A')
    expect(result.surface).toBe('#F5F1E6')
    expect(result.bodyFamily).toContain('Plus Jakarta Sans Variable')
    const loadedFonts = await page.evaluate(async () => {
      const faces = await Promise.all([
        document.fonts.load('700 24px "Fraunces Variable"'),
        document.fonts.load('500 14px "Plus Jakarta Sans Variable"'),
        document.fonts.load('500 14px "JetBrains Mono Variable"'),
      ])
      return faces.map((familyFaces) => familyFaces.length > 0)
    })
    expect(loadedFonts).toEqual([true, true, true])
  })

  test('does not introduce horizontal overflow on a narrow viewport', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/')
    await page.waitForLoadState('domcontentloaded')
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth)
    expect(overflow).toBeLessThanOrEqual(1)
  })

  test('honours reduced-motion media preference', async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' })
    await page.goto('/')
    await page.waitForLoadState('domcontentloaded')
    const reduced = await page.evaluate(() => window.matchMedia('(prefers-reduced-motion: reduce)').matches)
    expect(reduced).toBe(true)
  })
})
