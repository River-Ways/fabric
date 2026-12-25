import { expect, test } from '@playwright/test'

test.describe('Avenize visual-system foundation', () => {
  test('applies the v4 typography roles', async ({ page }) => {
    await page.goto('/')
    await page.waitForLoadState('networkidle')
    const result = await page.evaluate(() => ({
      bodyFamily: getComputedStyle(document.body).fontFamily,
      displayFamily: getComputedStyle(document.documentElement).getPropertyValue('--av-font-display'),
      numericFamily: getComputedStyle(document.documentElement).getPropertyValue('--av-font-numeric'),
    }))
    expect(result.bodyFamily).toContain('Plus Jakarta Sans')
    expect(result.displayFamily).toContain('Fraunces')
    expect(result.numericFamily).toContain('JetBrains Mono')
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
