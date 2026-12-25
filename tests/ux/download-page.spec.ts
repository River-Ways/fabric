import { expect, test } from '@playwright/test'

const releaseApi = 'https://api.github.com/repos/River-Ways/fabric/releases/latest'

test.describe('Avenize direct Android distribution page', () => {
  test('does not expose an APK link when no signed release is published', async ({ page }) => {
    await page.route(releaseApi, (route) => route.fulfill({ status: 404, body: JSON.stringify({ message: 'Not Found' }) }))
    await page.goto('/download/')
    await expect(page.getByRole('heading', { name: 'Android direct download' })).toBeVisible()
    await expect(page.locator('#android-unavailable')).toBeVisible()
    await expect(page.locator('#apk-download')).toBeHidden()
  })

  test('shows the APK only when both release assets and verified metadata exist', async ({ page }) => {
    const apkHash = 'a'.repeat(64)
    const signerHash = 'b'.repeat(64)
    await page.route(releaseApi, (route) => route.fulfill({
      status: 200,
      contentType: 'application/json',
      body: JSON.stringify({
        tag_name: 'v1.0.0',
        body: `APK SHA-256: ${apkHash}\nSigner certificate SHA-256: ${signerHash}`,
        assets: [
          { name: 'avenize-android.apk', size: 1024, browser_download_url: 'https://github.com/River-Ways/fabric/releases/download/v1.0.0/avenize-android.apk' },
          { name: 'avenize-android.apk.sha256', size: 128, browser_download_url: 'https://github.com/River-Ways/fabric/releases/download/v1.0.0/avenize-android.apk.sha256' },
        ],
      }),
    }))
    await page.goto('/download/')
    await expect(page.getByRole('link', { name: 'Download signed APK' })).toBeVisible()
    await expect(page.locator('#release-version')).toHaveText('v1.0.0')
    await expect(page.locator('#apk-sha')).toHaveText(apkHash.toUpperCase())
    await expect(page.locator('#signer-sha')).toHaveText(signerHash.toUpperCase())
    await expect(page.locator('#apk-download')).toHaveAttribute('href', /avenize-android\.apk$/)
  })

  test('rejects release metadata that lacks the signer fingerprint', async ({ page }) => {
    await page.route(releaseApi, (route) => route.fulfill({
      status: 200,
      contentType: 'application/json',
      body: JSON.stringify({
        tag_name: 'v1.0.1',
        body: 'APK SHA-256: ' + 'c'.repeat(64),
        assets: [
          { name: 'avenize-android.apk', size: 1024, browser_download_url: 'https://example.invalid/app.apk' },
          { name: 'avenize-android.apk.sha256', size: 128, browser_download_url: 'https://example.invalid/app.apk.sha256' },
        ],
      }),
    }))
    await page.goto('/download/')
    await expect(page.locator('#android-unavailable')).toBeVisible()
    await expect(page.locator('#apk-download')).toBeHidden()
  })
})
