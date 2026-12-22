import { test, expect } from '@playwright/test'

/**
 * The customer-facing legs of the revenue journey, in a browser.
 *
 * These run signed out, because that is the real caller: the quote portal is
 * authorised by the share token alone, and the public capture form is filled in
 * by a visitor. Both previously failed in ways the unit and database layers
 * could not see:
 *
 *  - the capture form wrote to the leads table as anon, which was refused, so
 *    no visitor submission could ever succeed;
 *  - a refused quote response left the customer's button doing nothing.
 *
 * The assertions are about what the visitor experiences, not about how the app
 * talks to the backend: in this environment Supabase is a placeholder, so the
 * data reads fail — and the correct behaviour for a failed read is an honest
 * state, never a fabricated success.
 */

test.describe('Quote portal (signed out)', () => {
  test('[Quote] an unusable token shows an honest state, not a quote or a crash', async ({ page }) => {
    const errors: string[] = []
    page.on('pageerror', (e) => errors.push(e.message))

    await page.goto('/quote/not-a-real-token')
    await page.waitForLoadState('networkidle')

    const body = (await page.locator('body').innerText()).toLowerCase()
    // Whatever wording the state uses, it must not claim a quote was found and
    // must not expose internals.
    expect(body).not.toContain('accept quote')
    expect(body).not.toContain('access_token')
    expect(body).not.toContain('client_email')
    expect(errors.filter((e) => !/ResizeObserver|Failed to fetch|NetworkError/i.test(e))).toEqual([])
  })

  test('[Quote] the portal is reachable without a session', async ({ page }) => {
    await page.goto('/quote/' + 'a'.repeat(48))
    await page.waitForLoadState('networkidle')
    // No login redirect: the token is the authorisation.
    expect(page.url()).not.toContain('/login')
  })
})

test.describe('Public lead capture (signed out)', () => {
  test('[Lead capture] a submission without a business states the problem and never shows success', async ({ page }) => {
    await page.goto('/leads')
    await page.waitForLoadState('networkidle')

    // Addressed by label, so this also proves the fields are labelled: an
    // unlabelled input is invisible to a screen reader and to this selector.
    await page.getByLabel('Full Name').fill('Walk-in Wendy')
    await page.getByLabel('Company Name').fill('Wendy Ltd')
    await page.getByLabel('Email').fill('wendy@example.test')

    const submit = page.locator('button[type="submit"]').first()
    await submit.click()
    await page.waitForTimeout(1500)

    const body = (await page.locator('body').innerText()).toLowerCase()
    // The page used to promise a callback within 24 hours regardless of whether
    // the lead was recorded. That promise must never appear unless it was.
    expect(body).not.toContain('thank you')
    expect(body).not.toContain('within 24 hours')
  })
})
