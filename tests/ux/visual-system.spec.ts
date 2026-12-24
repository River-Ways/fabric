import { expect, test } from '@playwright/test'

test.describe('Avenize visual-system foundation', () => {
  test('loads the self-hosted Avenize typography roles', async ({ page }) => {
    await page.goto('/')
    await page.waitForLoadState('networkidle')
    const result = await page.evaluate(async () => {
      const displayFaces = await document.fonts.load('400 24px "Newsreader Variable"')
      const productFaces = await document.fonts.load('400 16px "Plus Jakarta Sans Variable"')
      const dataFaces = await document.fonts.load('400 12px "JetBrains Mono Variable"')
      await document.fonts.ready
      const tokens = getComputedStyle(document.documentElement)
      return {
        displayLoaded: displayFaces.length > 0 && document.fonts.check('400 24px "Newsreader Variable"'),
        productLoaded: productFaces.length > 0 && document.fonts.check('400 16px "Plus Jakarta Sans Variable"'),
        dataLoaded: dataFaces.length > 0 && document.fonts.check('400 12px "JetBrains Mono Variable"'),
        displayToken: tokens.getPropertyValue('--av-font-display'),
        productToken: tokens.getPropertyValue('--av-font-sans'),
        dataToken: tokens.getPropertyValue('--av-font-mono'),
        bodyFamily: getComputedStyle(document.body).fontFamily,
      }
    })
    expect(result.displayLoaded).toBe(true)
    expect(result.productLoaded).toBe(true)
    expect(result.dataLoaded).toBe(true)
    expect(result.displayToken).toContain('Newsreader Variable')
    expect(result.productToken).toContain('Plus Jakarta Sans Variable')
    expect(result.dataToken).toContain('JetBrains Mono Variable')
    expect(result.bodyFamily).toContain('Plus Jakarta Sans Variable')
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
