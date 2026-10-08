import { test, expect, type Page } from '@playwright/test'

/**
 * Tap target size + spacing tests (WCAG 2.1, 44px minimum).
 *
 * Public surfaces (the login form) always run. The /app/* dashboard legs need a
 * real member session, so they are opt-in via PRODUCTION_E2E=1 +
 * E2E_EMAIL/E2E_PASSWORD: signed out, /app/dashboard redirects to login, so
 * scan-the-dashboard assertions would be scanning the wrong page.
 */

const MIN_TAP_TARGET = 44

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

async function signIn(page: Page) {
  if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')
  await page.goto('/login')
  await page.locator('input[type="email"]').fill(email)
  await page.locator('input[type="password"]').fill(password)
  await page.getByRole('button', { name: /^sign in$/i }).click()
  await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
}

test.describe('Tap Target Sizes (public)', () => {
  test.beforeEach(async ({ page }) => {
    await page.setViewportSize({ width: 375, height: 667 })
  })

  test('[Tap Target] Form inputs meet 44px minimum on mobile', async ({ page }) => {
    await page.goto('/login')
    await page.waitForLoadState('networkidle')

    const inputs = page.locator('input:not([type="hidden"]):not([type="checkbox"]):not([type="radio"])')
    const inputCount = await inputs.count()

    const violations: string[] = []
    for (let i = 0; i < inputCount; i++) {
      const input = inputs.nth(i)
      if (!(await input.isVisible().catch(() => false))) continue
      const box = await input.boundingBox()
      if (!box) continue
      if (box.height < MIN_TAP_TARGET) {
        const name = (await input.getAttribute('name')) || (await input.getAttribute('placeholder')) || 'input'
        violations.push(`Input "${name}" (height: ${Math.round(box.height)}px)`)
      }
    }

    if (violations.length > 0) console.log('Input tap target violations:', violations.join('\n'))
    expect.soft(violations, `${violations.length} inputs have height below ${MIN_TAP_TARGET}px`).toHaveLength(0)
  })
})

test.describe('Tap Target Sizes (authenticated)', () => {
  test.skip(!sessionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test.beforeEach(async ({ page }) => {
    await page.setViewportSize({ width: 375, height: 667 })
    await signIn(page)
  })

  test('[Tap Target] All buttons meet 44px minimum on mobile', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')

    const buttons = page.locator('button:not([disabled])')
    const buttonCount = await buttons.count()

    const violations: string[] = []
    for (let i = 0; i < buttonCount; i++) {
      const button = buttons.nth(i)
      if (!(await button.isVisible().catch(() => false))) continue
      const box = await button.boundingBox()
      if (!box) continue
      if (box.width < MIN_TAP_TARGET || box.height < MIN_TAP_TARGET) {
        const text = await button.textContent().catch(() => '[no text]')
        violations.push(`Button "${text?.substring(0, 30)}" (${Math.round(box.width)}x${Math.round(box.height)})`)
      }
    }

    if (violations.length > 0) console.log('Tap target violations:', violations.join('\n'))
    expect.soft(violations, `${violations.length} buttons have tap targets below ${MIN_TAP_TARGET}px`).toHaveLength(0)
  })

  test('[Tap Target] Icon-only buttons have proper size', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')

    const iconButtons = page.locator('button:has(svg)').filter({ hasText: /^$/ })
    const buttonCount = await iconButtons.count()

    const violations: string[] = []
    for (let i = 0; i < buttonCount; i++) {
      const button = iconButtons.nth(i)
      if (!(await button.isVisible().catch(() => false))) continue
      const box = await button.boundingBox()
      if (!box) continue
      if (box.width < MIN_TAP_TARGET || box.height < MIN_TAP_TARGET) {
        violations.push(`Icon button (${Math.round(box.width)}x${Math.round(box.height)})`)
      }
    }

    if (violations.length > 0) console.log('Icon button tap target violations:', violations.join('\n'))
    expect.soft(violations, `${violations.length} icon buttons have tap targets below ${MIN_TAP_TARGET}px`).toHaveLength(0)
  })
})

test.describe('Tap Target Spacing (authenticated)', () => {
  test.skip(!sessionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test.beforeEach(async ({ page }) => {
    await page.setViewportSize({ width: 375, height: 667 })
    await signIn(page)
  })

  test('[Spacing] Interactive elements have adequate spacing on mobile', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')

    const buttons = page.locator('button:visible')
    const buttonCount = await buttons.count()

    const boxes: { x: number; y: number; width: number; height: number }[] = []
    for (let i = 0; i < buttonCount; i++) {
      const box = await buttons.nth(i).boundingBox()
      if (box) boxes.push(box)
    }

    const violations: string[] = []
    for (let i = 0; i < boxes.length; i++) {
      for (let j = i + 1; j < boxes.length; j++) {
        const a = boxes[i]
        const b = boxes[j]
        const overlapX = Math.max(0, Math.min(a.x + a.width, b.x + b.width) - Math.max(a.x, b.x))
        const overlapY = Math.max(0, Math.min(a.y + a.height, b.y + b.height) - Math.max(a.y, b.y))
        if (overlapX > 10 && overlapY > 10) {
          violations.push(`Buttons ${i} and ${j} overlap (${Math.round(overlapX)}x${Math.round(overlapY)}px)`)
        }
      }
    }

    if (violations.length > 0) console.log('Button overlap violations:', violations.join('\n'))
    expect.soft(violations, `${violations.length} button overlap violations`).toHaveLength(0)
  })
})
