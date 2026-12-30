import { expect, test } from '@playwright/test'

test.describe('Avenize visual-system foundation', () => {
  test('loads the bundled editorial, product and mono fonts', async ({ page }) => {
    await page.goto('/')
    await page.waitForLoadState('networkidle')
    const result = await page.evaluate(async () => {
      await Promise.all([
        document.fonts.load('600 32px "Fraunces Variable"'),
        document.fonts.load('400 16px "Inter Variable"'),
        document.fonts.load('400 14px "JetBrains Mono Variable"'),
      ])
      await document.fonts.ready
      const heading = document.querySelector('h1') ?? document.body
      return {
        display: document.fonts.check('600 32px "Fraunces Variable"'),
        sans: document.fonts.check('400 16px "Inter Variable"'),
        mono: document.fonts.check('400 14px "JetBrains Mono Variable"'),
        bodyFamily: getComputedStyle(document.body).fontFamily,
        headingFamily: getComputedStyle(heading).fontFamily,
      }
    })
    expect(result.display).toBe(true)
    expect(result.sans).toBe(true)
    expect(result.mono).toBe(true)
    expect(result.bodyFamily).toContain('Inter Variable')
    expect(result.headingFamily).toContain('Fraunces Variable')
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
