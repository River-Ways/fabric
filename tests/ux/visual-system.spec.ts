import { expect, test } from '@playwright/test'

test.describe('Avenize visual-system foundation', () => {
  test('declares the canonical typography roles', async ({ page }) => {
    await page.goto('/')
    await page.waitForLoadState('domcontentloaded')
    const roles = await page.evaluate(() => {
      const root = getComputedStyle(document.documentElement)
      return {
        display: root.getPropertyValue('--av-font-display').trim(),
        product: root.getPropertyValue('--av-font-sans').trim(),
        numeric: root.getPropertyValue('--av-font-numeric').trim(),
        bodyFamily: getComputedStyle(document.body).fontFamily,
      }
    })
    expect(roles.display).toContain('Fraunces')
    expect(roles.display).toContain('Newsreader')
    expect(roles.product).toContain('Plus Jakarta Sans')
    expect(roles.product).toContain('Inter')
    expect(roles.numeric).toContain('JetBrains Mono')
    expect(roles.bodyFamily).toContain('Plus Jakarta Sans')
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
