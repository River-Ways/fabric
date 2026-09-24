import { test, expect } from '@playwright/test'

/**
 * The cookie consent banner is `position: fixed` at the viewport bottom. On a
 * short phone viewport a tall banner sat on top of the signed-out entry points
 * (Sign in, Sign in with a passkey, Forgot password, Send reset link) and, on
 * pages with no spare scroll height, those controls could not be reached at
 * all. CookieConsent now reserves its measured height as bottom padding on
 * <body>, so page content always scrolls clear of the banner.
 *
 * These tests fail if that reservation is removed or a later `body` padding
 * rule starts overriding it again (see the mobile media query in index.css).
 */

const PHONE = { width: 375, height: 667 }

async function bannerState(page: import('@playwright/test').Page) {
  return page.evaluate(() => {
    const accept = Array.from(document.querySelectorAll('button')).find(
      (el) => (el.textContent || '').trim() === 'Accept All',
    )
    const banner = accept?.closest('div.fixed') as HTMLElement | null
    const reserved = getComputedStyle(document.body).paddingBottom
    return {
      visible: !!banner,
      bannerHeight: banner ? Math.round(banner.getBoundingClientRect().height) : 0,
      reserved: Math.round(parseFloat(reserved) || 0),
    }
  })
}

test.describe('Cookie banner does not trap signed-out entry points', () => {
  test.use({ viewport: PHONE })

  for (const route of ['/login', '/forgot-password']) {
    test(`[Cookie Banner] ${route} keeps its controls reachable`, async ({ page }) => {
      await page.goto(route)
      await page.waitForTimeout(2500)

      const before = await bannerState(page)
      // The regression only exists while the banner is actually showing.
      test.skip(!before.visible, 'banner already dismissed in this browser profile')

      // The banner's height must be reserved, otherwise nothing on the page can
      // scroll out from under it.
      expect(before.reserved, `body must reserve the banner height`).toBeGreaterThanOrEqual(
        before.bannerHeight - 4,
      )

      const overflow = await page.evaluate(
        () => document.documentElement.scrollHeight - document.documentElement.clientHeight,
      )
      expect(overflow, `page must be scrollable past the banner`).toBeGreaterThan(
        before.bannerHeight - 4,
      )
    })
  }

  test('[Cookie Banner] every primary CTA is genuinely clickable', async ({ page }) => {
    await page.goto('/login')
    await page.waitForTimeout(2500)

    const state = await bannerState(page)
    test.skip(!state.visible, 'banner already dismissed in this browser profile')

    for (const name of [/^Sign in$/i, /passkey/i, /forgot password/i, /set up your business/i]) {
      await expect(
        page.getByRole('button', { name }).or(page.getByRole('link', { name })).first(),
        `${name} must be reachable`,
      ).toBeVisible()
      // A covered element still passes toBeVisible(); only a real click proves
      // nothing is stacked on top of it.
      await page.getByRole('button', { name }).or(page.getByRole('link', { name })).first()
        .click({ trial: true, timeout: 5000 })
    }
  })
})
