import { test, expect, type Page } from '@playwright/test'

/**
 * Pixel-level visual regression tests.
 *
 * Baselines are project-specific (Chromium and Mobile Safari) and must be
 * generated/reviewed on the same CI operating system and browser revisions
 * used by the required visual gate.
 *
 * Public surfaces run without credentials. Authenticated surfaces require an
 * explicitly supplied real member session and remain opt-in.
 */

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

const PUBLIC_PAGES = [
  { name: 'Marketing Home', path: '/', snapshot: 'marketing-home.png' },
  { name: 'Login', path: '/login', snapshot: 'login.png' },
  { name: 'Signup', path: '/signup', snapshot: 'signup.png' },
]

const AUTH_PAGES = [
  { name: 'Dashboard', path: '/app/dashboard', snapshot: 'dashboard.png' },
  { name: 'CRM', path: '/app/crm', snapshot: 'crm.png' },
]

async function prepareForVisualSnapshot(page: Page) {
  await page.waitForLoadState('networkidle')
  await page.evaluate(async () => {
    if ('fonts' in document) await document.fonts.ready
  })
  await page.addStyleTag({
    content: `
      *,
      *::before,
      *::after {
        animation-duration: 0s !important;
        animation-delay: 0s !important;
        transition-duration: 0s !important;
        scroll-behavior: auto !important;
        caret-color: transparent !important;
      }
    `,
  })
}

async function assertVisualBaseline(page: Page, snapshot: string) {
  await prepareForVisualSnapshot(page)
  await expect(page).toHaveScreenshot(snapshot, {
    fullPage: false,
    animations: 'disabled',
    caret: 'hide',
    scale: 'css',
  })
}

test.describe('Visual regression (public)', () => {
  for (const pageConfig of PUBLIC_PAGES) {
    test(`[Visual] ${pageConfig.name} matches its approved baseline`, async ({ page }) => {
      await page.goto(pageConfig.path)
      await assertVisualBaseline(page, pageConfig.snapshot)
    })
  }
})

test.describe('Visual regression (authenticated)', () => {
  test.skip(
    !sessionEnabled,
    'Requires an explicitly enabled real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.'
  )

  test.beforeEach(async ({ page }) => {
    if (!email || !password) {
      throw new Error('E2E_EMAIL and E2E_PASSWORD are required when PRODUCTION_E2E=1.')
    }

    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
  })

  for (const pageConfig of AUTH_PAGES) {
    test(`[Visual] ${pageConfig.name} matches its approved baseline`, async ({ page }) => {
      await page.goto(pageConfig.path)
      await assertVisualBaseline(page, pageConfig.snapshot)
    })
  }
})

test.describe('Responsive layout regression', () => {
  test('marketing home has no horizontal overflow at mobile width', async ({ page }) => {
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
    await page.locator('body').click()
    await page.keyboard.press('Tab')

    const focusVisible = await page.evaluate(() => {
      const active = document.activeElement
      return active instanceof HTMLElement && active.matches(':focus-visible')
    })

    expect(focusVisible).toBe(true)
  })

  test('mobile navigation exposes controls and closes with Escape', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/')

    const menuButton = page.locator('button[aria-controls="avenize-mobile-navigation"]')
    const mobileNavigation = page.getByRole('navigation', { name: 'Mobile' })

    await expect(menuButton).toBeVisible()
    await expect(menuButton).toHaveAttribute('aria-controls', 'avenize-mobile-navigation')
    await expect(menuButton).toHaveAttribute('aria-expanded', 'false')

    await menuButton.click()
    await expect(mobileNavigation).toBeVisible()
    await expect(menuButton).toHaveAttribute('aria-expanded', 'true')

    await page.getByRole('link', { name: /Why Avenize/ }).last().focus()
    await page.keyboard.press('Escape')

    await expect(mobileNavigation).toBeHidden()
    await expect(menuButton).toHaveAttribute('aria-expanded', 'false')
    await expect(menuButton).toBeFocused()
  })

  test('perspective tabs support arrow-key navigation and roving tabindex', async ({ page }) => {
    await page.goto('/')
    await page.waitForLoadState('networkidle')

    const tabs = page.getByRole('tab')
    await expect(tabs.first()).toBeVisible()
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

    const tabbable = await page.evaluate(() =>
      Array.from(document.querySelectorAll('[role="tab"]'))
        .filter(element => element.getAttribute('tabindex') === '0').length
    )
    expect(tabbable).toBe(1)
  })
})

  test('homepage disables non-essential motion when reduced motion is requested', async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' })
    await page.goto('/')
    await page.waitForLoadState('networkidle')

    const motion = await page.evaluate(() => {
      const selectors = [
        '.av-business-stage__halo',
        '.av-business-stage__ring',
        '.av-business-core',
        '.av-flow-node',
        '.av-map-path',
      ]
      const transitions = [
        '.av-home-primary',
        '.av-home-secondary',
        '.av-perspective-tab',
        '.av-map-node',
        '.av-module-tile',
      ]

      const revealNodes = Array.from(document.querySelectorAll<HTMLElement>('[data-home-reveal]'))
      return {
        animations: selectors.map((selector) => {
          const element = document.querySelector(selector)
          return element ? getComputedStyle(element).animationName : null
        }),
        transitionDurations: transitions.map((selector) => {
          const element = document.querySelector(selector)
          return element ? getComputedStyle(element).transitionDuration : null
        }),
        revealNodeCount: revealNodes.length,
        unrevealedNodeCount: revealNodes.filter((node) => node.dataset.visible !== 'true').length,
        hiddenRevealCount: revealNodes.filter((node) => {
          const style = getComputedStyle(node)
          return style.opacity !== '1' || style.transform !== 'none'
        }).length,
      }
    })

    expect(motion.animations.every((name) => name === 'none')).toBe(true)
    expect(
      motion.transitionDurations.every((duration) =>
        duration.split(',').every((value) => Number.parseFloat(value) <= 0.001)
      )
    ).toBe(true)
    expect(motion.revealNodeCount).toBeGreaterThan(0)
    expect(motion.unrevealedNodeCount).toBe(0)
    expect(motion.hiddenRevealCount).toBe(0)
  })
