import { expect, test } from '@playwright/test'

test('public Avenize homepage progressively enhances without losing the accessible map', async ({ page }) => {
  const pageErrors: string[] = []
  const threeChunkRequests: string[] = []
  const reactChunkRequests: string[] = []
  page.on('pageerror', (error) => pageErrors.push(error.message))
  page.on('request', (request) => {
    if (request.url().includes('vendor-three')) threeChunkRequests.push(request.url())
    if (request.url().includes('vendor-react')) reactChunkRequests.push(request.url())
  })

  const response = await page.goto('/marketing/index.html', { waitUntil: 'domcontentloaded' })
  expect(response?.status()).toBe(200)

  await expect(page.locator('.home-hero h1')).toBeVisible()
  await expect(page.locator('#avenize-shader-root canvas')).toHaveCount(1, { timeout: 10_000 })
  expect(threeChunkRequests).toHaveLength(0)
  expect(reactChunkRequests).toHaveLength(0)
  await expect(page.locator('[data-avenize-liquid-mark] .av-liquid-mark svg path')).toHaveCount(3)
  await expect.poll(() => page.evaluate(() => Boolean(customElements.get('liquid-glass')))).toBe(true)
  await expect(page.locator('liquid-glass.home-product-glass-surface')).toHaveAttribute('preset', 'clear')

  const inlineExecutableScripts = await page
    .locator('script:not([src]):not([type="application/ld+json"])')
    .count()
  expect(inlineExecutableScripts).toBe(0)

  const work = page.locator('.relationship-node[data-topic="work"]')
  await work.click()
  await expect(page.locator('#insight-title')).toHaveText('Projects reveal their dependencies.')
  await expect(page.locator('#insight-copy')).toContainText('milestones, blockers and owners')
  await expect(work).toHaveAttribute('aria-pressed', 'true')

  await page.locator('#relationship-map').scrollIntoViewIfNeeded()
  const supportsWebGL = await page.evaluate(() => {
    const probe = document.createElement('canvas')
    const context = probe.getContext('webgl2') || probe.getContext('webgl')
    const supported = Boolean(context)
    context?.getExtension('WEBGL_lose_context')?.loseContext()
    return supported
  })
  const reducedMotion = await page.evaluate(() =>
    window.matchMedia('(prefers-reduced-motion: reduce)').matches,
  )

  if (supportsWebGL && !reducedMotion) {
    await expect(page.locator('#avenize-3d-root canvas')).toHaveCount(1, { timeout: 15_000 })
    expect(threeChunkRequests.length).toBeGreaterThan(0)
    expect(reactChunkRequests.length).toBeGreaterThan(0)
  } else {
    await expect(page.locator('.relationship-node')).toHaveCount(4)
  }

  await page.getByRole('link', { name: 'Explore the experience' }).click()
  await expect(page).toHaveURL(/\/experience$/)
  await expect(page.locator('.av-exp[data-avenize-surface="public"]')).toBeVisible()
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Explore Avenize before you sign up.')
  const capabilityTabs = page.getByRole('tab')
  await expect(capabilityTabs).toHaveCount(5)
  await expect(capabilityTabs.nth(0)).toHaveAttribute('aria-selected', 'true')
  await capabilityTabs.nth(0).focus()
  await page.keyboard.press('ArrowRight')
  await expect(capabilityTabs.nth(1)).toHaveAttribute('aria-selected', 'true')
  await expect(page.getByRole('tabpanel')).toContainText('No customers yet')
  await expect(page.locator('.av-exp-top__mark svg')).toHaveCount(1)
  await expect(page.locator('.av-exp-hero__shader canvas')).toHaveCount(1)
  const desktopViewport = (page.viewportSize()?.width ?? 0) > 640
  if (supportsWebGL && !reducedMotion && desktopViewport) {
    await expect(page.locator('[data-avenize-scene="experience"] .av-3d-canvas canvas')).toHaveCount(1, { timeout: 15_000 })
  } else {
    await expect(page.locator('[data-avenize-scene="experience"] canvas')).toHaveCount(0)
  }

  expect(pageErrors).toEqual([])
})
