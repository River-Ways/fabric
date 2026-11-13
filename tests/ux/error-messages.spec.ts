import { test, expect, type Page } from '@playwright/test'

const RAW_DB_ERROR_PATTERNS = [
  /postgres/i,
  /constraint/i,
  /violates/i,
  /null value/i,
  /23505/i,
  /23503/i,
  /23502/i,
  /ERROR\s+\d+/i,
  /SYNTAX_ERROR/i,
  /stack trace/i,
  /at\s+.*\.(ts|js):\d+:\d+/i,
]

async function openWorkspaceSignup(page: Page) {
  await page.goto('/signup')
  await page.getByRole('button', { name: 'Set up a workspace' }).click()
  await expect(page.getByRole('heading', { name: 'Set up your business' })).toBeVisible()
}

function expectNoRawDatabaseDetails(message: string) {
  for (const pattern of RAW_DB_ERROR_PATTERNS) {
    expect(message).not.toMatch(pattern)
  }
}

test.describe('Error and validation states', () => {
  test('[Error Messages] empty login fields are blocked by required-field validation', async ({ page }) => {
    await page.goto('/login')
    const email = page.getByLabel('Email')
    const password = page.getByLabel('Password')

    await expect(email).toHaveAttribute('required', '')
    await expect(password).toHaveAttribute('required', '')
    await page.getByRole('button', { name: 'Sign in' }).click()

    const states = await Promise.all([
      email.evaluate(element => {
        const input = element as HTMLInputElement
        return { missing: input.validity.valueMissing, message: input.validationMessage }
      }),
      password.evaluate(element => {
        const input = element as HTMLInputElement
        return { missing: input.validity.valueMissing, message: input.validationMessage }
      }),
    ])

    for (const state of states) {
      expect(state.missing).toBe(true)
      expect(state.message.trim()).not.toBe('')
      expectNoRawDatabaseDetails(state.message)
    }
    await expect(page.getByRole('alert')).toHaveCount(0)
  })

  test('[Error Messages] invalid credentials receive a safe, actionable message', async ({ page }) => {
    await page.route('**/auth/v1/token*', route => route.fulfill({
      status: 400,
      contentType: 'application/json',
      body: JSON.stringify({ message: 'Invalid login credentials', error: 'invalid_grant' }),
    }))
    await page.goto('/login')
    await page.getByLabel('Email').fill('member@example.test')
    await page.getByLabel('Password').fill('not-a-real-password')
    await page.getByRole('button', { name: 'Sign in' }).click()

    const alert = page.getByRole('alert')
    await expect(alert).toHaveText('Email or password is incorrect.')
    expectNoRawDatabaseDetails((await alert.textContent()) || '')
  })

  test('[Error Messages] network failures are translated instead of exposing transport details', async ({ page }) => {
    await page.route('**/auth/v1/token*', route => route.abort('failed'))
    await page.goto('/login')
    await page.getByLabel('Email').fill('member@example.test')
    await page.getByLabel('Password').fill('not-a-real-password')
    await page.getByRole('button', { name: 'Sign in' }).click()

    const alert = page.getByRole('alert')
    await expect(alert).toHaveText("We couldn't reach the sign-in service. Check your connection and try again.")
    const message = (await alert.textContent()) || ''
    expect(message).not.toMatch(/fetch|network|ECONNREFUSED/i)
    expectNoRawDatabaseDetails(message)
  })

  test('[Loading] login announces its pending state while authentication is in flight', async ({ page }) => {
    await page.route('**/auth/v1/token*', async route => {
      await new Promise(resolve => setTimeout(resolve, 800))
      await route.fulfill({
        status: 400,
        contentType: 'application/json',
        body: JSON.stringify({ message: 'Invalid login credentials', error: 'invalid_grant' }),
      })
    })
    await page.goto('/login')
    await page.getByLabel('Email').fill('member@example.test')
    await page.getByLabel('Password').fill('not-a-real-password')
    await page.getByRole('button', { name: 'Sign in' }).click()

    const pending = page.getByRole('button', { name: 'Signing in…' })
    await expect(pending).toHaveAttribute('aria-busy', 'true')
    await expect(pending).toBeDisabled()
    await expect(page.getByRole('alert')).toHaveText('Email or password is incorrect.')
  })

  test('[Validation] signup rejects an invalid email before any account request', async ({ page }) => {
    await openWorkspaceSignup(page)
    const email = page.getByLabel('Work Email')
    await email.fill('not-an-email')

    const state = await email.evaluate(element => {
      const input = element as HTMLInputElement
      return { typeMismatch: input.validity.typeMismatch, message: input.validationMessage }
    })
    expect(state.typeMismatch).toBe(true)
    expect(state.message.trim()).not.toBe('')
    expectNoRawDatabaseDetails(state.message)
  })

  test('[Validation] signup explains mismatched passwords and associates the error with the field', async ({ page }) => {
    await openWorkspaceSignup(page)
    await page.getByLabel('Password', { exact: true }).fill('ValidPass123!')
    const confirm = page.getByLabel('Confirm Password', { exact: true })
    await confirm.fill('DifferentPass123!')
    await confirm.blur()

    await expect(page.getByRole('alert')).toHaveText('Passwords do not match')
    await expect(confirm).toHaveAttribute('aria-invalid', 'true')
    await expect(confirm).toHaveAttribute('aria-describedby', 'confirm-password-error')
  })
})
