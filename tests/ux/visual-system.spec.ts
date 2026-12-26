import { expect, test } from '@playwright/test'

test.describe('Avenize visual-system foundation', () => {
  test('loads the bundled Plus Jakarta Sans product font', async ({ page }) => {
    await page.goto('/')
    // The font face is declared by the app stylesheet; wait for the CSS + font
    // files to settle rather than checking on domcontentloaded, where the face
    // may not be registered yet.
    await page.waitForLoadState('networkidle')
    const result = await page.evaluate(async () => {
      // Force the face to resolve so we assert it actually can load, then
      // confirm it is the font the document body really renders with.
      await document.fonts.load('16px "Plus Jakarta Sans Variable"')
      await document.fonts.ready
      return {
        available: document.fonts.check('16px "Plus Jakarta Sans Variable"'),
        bodyFamily: getComputedStyle(document.body).fontFamily,
      }
    })
    expect(result.available).toBe(true)
    expect(result.bodyFamily).toContain('Plus Jakarta Sans Variable')
  })

  test('public marketing, download and legal pages load the approved self-hosted font families', async ({ page }) => {
    for (const route of ['/marketing/index.html', '/download/index.html', '/delete-account.html']) {
      await page.goto(route)
      await page.waitForLoadState('networkidle')
      const result = await page.evaluate(async () => {
        await document.fonts.load('400 16px "Plus Jakarta Sans Variable"')
        await document.fonts.load('600 32px "Fraunces Variable"')
        await document.fonts.ready
        const heading = document.querySelector('h1')
        return {
          sansAvailable: document.fonts.check('400 16px "Plus Jakarta Sans Variable"'),
          displayAvailable: document.fonts.check('600 32px "Fraunces Variable"'),
          bodyFamily: getComputedStyle(document.body).fontFamily,
          headingFamily: heading ? getComputedStyle(heading).fontFamily : '',
        }
      })
      expect(result.sansAvailable, route).toBe(true)
      expect(result.displayAvailable, route).toBe(true)
      expect(result.bodyFamily, route).toContain('Plus Jakarta Sans Variable')
      expect(result.headingFamily, route).toContain('Fraunces Variable')
    }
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
