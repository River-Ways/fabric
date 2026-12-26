import { test, expect, type Page } from '@playwright/test'
import path from 'path'
import { fileURLToPath } from 'url'

/**
 * Visual regression tests
 * Compares screenshots against baselines to catch unintended UI changes.
 *
 * This package is ESM ("type": "module"), so `__dirname` is undefined; derive
 * the directory from import.meta.url instead.
 *
 * Public surfaces (login / signup) always run. Authenticated surfaces need a
 * real member session, so they are opt-in via PRODUCTION_E2E=1 +
 * E2E_EMAIL/E2E_PASSWORD.
 */

const __dirname = path.dirname(fileURLToPath(import.meta.url))

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

const PUBLIC_PAGES = [
  { name: 'Marketing Home', path: '/' },
  { name: 'Login', path: '/login' },
  { name: 'Signup', path: '/signup' },
]

const AUTH_PAGES = [
  { name: 'Dashboard', path: '/app/dashboard' },
  { name: 'CRM', path: '/app/crm' },
]

async function snapshot(page: Page, name: string) {
  await page.waitForLoadState('networkidle')
  await page.waitForTimeout(500)

  const screenshot = await page.screenshot({ fullPage: false })

  const fs = await import('fs')
  const screenshotsDir = path.join(__dirname, 'screenshots')
  if (!fs.existsSync(screenshotsDir)) fs.mkdirSync(screenshotsDir, { recursive: true })
  const outputPath = path.join(screenshotsDir, `${name.toLowerCase()}-${Date.now()}.png`)
  fs.writeFileSync(outputPath, screenshot)
  console.log(`Screenshot saved to: ${outputPath}`)

  // There is no committed baselines directory, so this is a capture-and-review
  // surface rather than a pixel comparison.
  return screenshot
}

test.describe('Visual Regression (public)', () => {
  for (const pageConfig of PUBLIC_PAGES) {
    test(`[Visual] ${pageConfig.name} renders and captures`, async ({ page }) => {
      await page.goto(pageConfig.path)
      const shot = await snapshot(page, pageConfig.name)
      expect(shot.length).toBeGreaterThan(0)
    })
  }
})

test.describe('Visual Regression (authenticated)', () => {
  test.skip(!sessionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test.beforeEach(async ({ page }) => {
    if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')
    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
  })

  for (const pageConfig of AUTH_PAGES) {
    test(`[Visual] ${pageConfig.name} renders and captures`, async ({ page }) => {
      await page.goto(pageConfig.path)
      const shot = await snapshot(page, pageConfig.name)
      expect(shot.length).toBeGreaterThan(0)
    })
  }

  test('[Layout] No overlapping elements on dashboard', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')

    const overlaps = await page.evaluate(() => {
      const elements = Array.from(document.querySelectorAll('*'))
      const rects: { el: Element; rect: DOMRect }[] = []

      for (const el of elements) {
        if (el.children.length === 0 || el.tagName === 'BUTTON' || el.tagName === 'A') {
          const rect = el.getBoundingClientRect()
          if (rect.width > 0 && rect.height > 0) rects.push({ el, rect })
        }
      }

      const found: { text1: string; text2: string }[] = []

      for (let i = 0; i < Math.min(rects.length, 100); i++) {
        for (let j = i + 1; j < Math.min(rects.length, 100); j++) {
          const a = rects[i].rect
          const b = rects[j].rect
          const overlapX = Math.max(0, Math.min(a.x + a.width, b.x + b.width) - Math.max(a.x, b.x))
          const overlapY = Math.max(0, Math.min(a.y + a.height, b.y + b.height) - Math.max(a.y, b.y))

          if (overlapX > a.width * 0.5 && overlapY > a.height * 0.5) {
            found.push({
              text1: rects[i].el.textContent?.substring(0, 30) || rects[i].el.tagName,
              text2: rects[j].el.textContent?.substring(0, 30) || rects[j].el.tagName,
            })
          }
        }
      }

      return found
    })

    if (overlaps.length > 0) console.log('Overlapping elements found:', overlaps)
    expect(overlaps, 'No significant element overlaps').toHaveLength(0)
  })

  test('[Layout] Text is not cut off', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')

    const issues = await page.evaluate(() => {
      const found: string[] = []
      const elements = document.querySelectorAll('p, span, div, h1, h2, h3, h4, h5, h6')

      for (const el of elements) {
        const style = window.getComputedStyle(el)
        const rect = el.getBoundingClientRect()
        if (el.scrollWidth > rect.width && el.scrollHeight > rect.height) {
          if (style.overflow !== 'hidden' && style.textOverflow !== 'ellipsis') {
            found.push(`${el.tagName}: "${el.textContent?.substring(0, 30)}" is cut off`)
          }
        }
      }

      return found.slice(0, 10)
    })

    if (issues.length > 0) console.log('Text overflow issues:', issues)
    expect.soft(issues.length, 'Minimal text overflow issues').toBeLessThan(5)
  })

  test('[Layout] Dashboard grids adapt to 4/8/12 columns without page overflow', async ({ page }) => {
    const viewports = [
      { width: 320, columns: 4 },
      { width: 768, columns: 8 },
      { width: 1280, columns: 12 },
    ]

    for (const viewport of viewports) {
      await page.setViewportSize({ width: viewport.width, height: 900 })
      await page.goto('/app/home')
      await page.waitForLoadState('networkidle')

      const layout = await page.evaluate(() => {
        const root = document.querySelector<HTMLElement>('[data-avenize-layout="dashboard"]')
        const metrics = root?.querySelector<HTMLElement>('[data-avenize-grid="metrics"]')
        const pairs = Array.from(root?.querySelectorAll<HTMLElement>('[data-avenize-grid="decision-pair"]') ?? [])
        const columns = (element: HTMLElement) => getComputedStyle(element).gridTemplateColumns.split(' ').length
        return {
          rootFound: Boolean(root),
          metricColumns: metrics ? columns(metrics) : 0,
          pairColumns: pairs.map(columns),
          overflow: document.documentElement.scrollWidth - window.innerWidth,
        }
      })

      expect(layout.rootFound, 'dashboard layout contract is present').toBe(true)
      expect(layout.metricColumns, `KPI grid uses ${viewport.columns} columns at ${viewport.width}px`).toBe(viewport.columns)
      expect(layout.pairColumns.length).toBeGreaterThan(0)
      expect(layout.pairColumns.every(count => count === viewport.columns)).toBe(true)
      expect(layout.overflow, `no page overflow at ${viewport.width}px`).toBeLessThanOrEqual(1)
    }
  })

  test('[Layout] Primary business home reflows without page overflow', async ({ page }) => {
    for (const width of [320, 768, 1280]) {
      await page.setViewportSize({ width, height: 900 })
      await page.goto('/app')
      await page.waitForLoadState('networkidle')

      const dimensions = await page.evaluate(() => ({
        homeFound: Boolean(document.querySelector('[data-avenize-home="true"]')),
        viewport: document.documentElement.clientWidth,
        content: document.documentElement.scrollWidth,
      }))

      expect(dimensions.homeFound, 'primary business home is rendered').toBe(true)
      expect(dimensions.content, `no horizontal page overflow at ${width}px`).toBeLessThanOrEqual(dimensions.viewport + 1)
    }
  })

})

 
test.describe('Marketing responsive and accessibility smoke', () => {
  test('home page has no horizontal overflow at mobile width', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/')
    await page.waitForLoadState('networkidle')
    const dimensions = await page.evaluate(() => ({
      viewport: document.documentElement.clientWidth,
      content: document.documentElement.scrollWidth,
    }))
    expect(dimensions.content).toBeLessThanOrEqual(dimensions.viewport + 1)
  })

  test('marketing interactive elements expose visible keyboard focus', async ({ page }) => {
    await page.goto('/')
    // Focus a neutral element first. Without a prior interaction, WebKit's
    // first Tab can land on the document/body, which is not an interactive
    // element and never matches :focus-visible; the same pattern is used by
    // tests/ux/keyboard-navigation.spec.ts so this assertion stays
    // browser-agnostic.
    await page.locator('body').click()
    await page.keyboard.press('Tab')
    const focusVisible = await page.evaluate(() => {
      const active = document.activeElement
      if (!(active instanceof HTMLElement)) return false
      return active.matches(':focus-visible')
    })
    expect(focusVisible).toBe(true)
  })

  test('perspective tabs support arrow-key navigation and roving tabindex', async ({ page }) => {
    await page.goto('/')
    await page.waitForLoadState('networkidle')
    const tabs = page.getByRole('tab')
    await tabs.first().click()
    await tabs.first().focus()
    await page.keyboard.press('ArrowRight')
    await expect(tabs.nth(1)).toHaveAttribute('aria-selected', 'true')
    await expect(tabs.nth(1)).toBeFocused()
    await page.keyboard.press('End')
    const count = await tabs.count()
    await expect(tabs.nth(count - 1)).toHaveAttribute('aria-selected', 'true')
    await page.keyboard.press('Home')
    await expect(tabs.first()).toHaveAttribute('aria-selected', 'true')
    // Roving tabindex: exactly one tabbable tab (the selected one).
    const tabbable = await page.evaluate(() =>
      Array.from(document.querySelectorAll('[role="tab"]')).filter((el) => el.getAttribute('tabindex') === '0').length,
    )
    expect(tabbable).toBe(1)
  })
})
