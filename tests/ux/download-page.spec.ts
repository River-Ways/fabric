import { expect, test } from '@playwright/test'

const releaseApi = 'https://api.github.com/repos/River-Ways/fabric/releases?per_page=20'

test.describe('Avenize direct Android distribution page', () => {
  test('does not expose an APK link when no signed release is published', async ({ page }) => {
    await page.route(releaseApi, (route) => route.fulfill({ status: 404, body: JSON.stringify([]) }))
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
      body: JSON.stringify([{
        tag_name: 'v1.0.0',
        body: `APK SHA-256: ${apkHash}\nSigner certificate SHA-256: ${signerHash}`,
        assets: [
          { name: 'avenize-android.apk', size: 1024, browser_download_url: 'https://github.com/River-Ways/fabric/releases/download/v1.0.0/avenize-android.apk' },
          { name: 'avenize-android.apk.sha256', size: 128, browser_download_url: 'https://github.com/River-Ways/fabric/releases/download/v1.0.0/avenize-android.apk.sha256' },
        ],
      }]),
    }))
    await page.goto('/download/')
    await expect(page.getByRole('link', { name: 'Download signed APK' })).toBeVisible()
    await expect(page.locator('#release-version')).toHaveText('v1.0.0')
    await expect(page.locator('#apk-sha')).toHaveText(apkHash.toUpperCase())
    await expect(page.locator('#signer-sha')).toHaveText(signerHash.toUpperCase())
    await expect(page.locator('#apk-download')).toHaveAttribute('href', /avenize-android\.apk$/)
  })


  test('does not fall back to an older APK when the newest stable release is incomplete', async ({ page }) => {
    const oldHash = 'd'.repeat(64)
    const oldSigner = 'e'.repeat(64)
    await page.route(releaseApi, (route) => route.fulfill({
      status: 200,
      contentType: 'application/json',
      body: JSON.stringify([
        { tag_name: 'v1.1.0', draft: false, prerelease: false, body: 'Release notes', assets: [] },
        {
          tag_name: 'v1.0.0',
          draft: false,
          prerelease: false,
          body: `APK SHA-256: ${oldHash}\\nSigner certificate SHA-256: ${oldSigner}`,
          assets: [
            { name: 'avenize-android.apk', size: 1024, browser_download_url: 'https://github.com/River-Ways/fabric/releases/download/v1.0.0/avenize-android.apk' },
            { name: 'avenize-android.apk.sha256', size: 128, browser_download_url: 'https://github.com/River-Ways/fabric/releases/download/v1.0.0/avenize-android.apk.sha256' },
          ],
        },
      ]),
    }))
    await page.goto('/download/')
    await expect(page.locator('#android-unavailable')).toBeVisible()
    await expect(page.locator('#apk-download')).toBeHidden()
  })

  test('ignores prerelease APKs and keeps the latest stable release', async ({ page }) => {
    const stableHash = 'f'.repeat(64)
    const stableSigner = '1'.repeat(64)
    await page.route(releaseApi, (route) => route.fulfill({
      status: 200,
      contentType: 'application/json',
      body: JSON.stringify([
        {
          tag_name: 'v1.1.0-rc1',
          draft: false,
          prerelease: true,
          body: `APK SHA-256: ${'2'.repeat(64)}\\nSigner certificate SHA-256: ${'3'.repeat(64)}`,
          assets: [
            { name: 'avenize-android.apk', size: 1024, browser_download_url: 'https://example.invalid/prerelease.apk' },
            { name: 'avenize-android.apk.sha256', size: 128, browser_download_url: 'https://example.invalid/prerelease.sha256' },
          ],
        },
        {
          tag_name: 'v1.0.0',
          draft: false,
          prerelease: false,
          body: `APK SHA-256: ${stableHash}\\nSigner certificate SHA-256: ${stableSigner}`,
          assets: [
            { name: 'avenize-android.apk', size: 1024, browser_download_url: 'https://github.com/River-Ways/fabric/releases/download/v1.0.0/avenize-android.apk' },
            { name: 'avenize-android.apk.sha256', size: 128, browser_download_url: 'https://github.com/River-Ways/fabric/releases/download/v1.0.0/avenize-android.apk.sha256' },
          ],
        },
      ]),
    }))
    await page.goto('/download/')
    await expect(page.locator('#release-version')).toHaveText('v1.0.0')
    await expect(page.locator('#apk-download')).toHaveAttribute('href', /v1\.0\.0\/avenize-android\.apk$/)
  })

  test('rejects release metadata that lacks the signer fingerprint', async ({ page }) => {
    await page.route(releaseApi, (route) => route.fulfill({
      status: 200,
      contentType: 'application/json',
      body: JSON.stringify([{
        tag_name: 'v1.0.1',
        body: 'APK SHA-256: ' + 'c'.repeat(64),
        assets: [
          { name: 'avenize-android.apk', size: 1024, browser_download_url: 'https://example.invalid/app.apk' },
          { name: 'avenize-android.apk.sha256', size: 128, browser_download_url: 'https://example.invalid/app.apk.sha256' },
        ],
      }]),
    }))
    await page.goto('/download/')
    await expect(page.locator('#android-unavailable')).toBeVisible()
    await expect(page.locator('#apk-download')).toBeHidden()
  })
})

test('web app exposes its own install manifest for no-store Android installation', async ({ page }) => {
  await page.goto('/')
  await expect(page.locator('link[rel="manifest"]')).toHaveAttribute('href', '/manifest.json')
  const response = await page.request.get('/manifest.json')
  expect(response.ok()).toBeTruthy()
  const manifest = await response.json()
  expect(manifest.start_url).toBe('https://app.avenize.com/app')
  expect(manifest.scope).toBe('https://app.avenize.com/')
  expect(manifest.display).toBe('standalone')
  expect(manifest.icons).toEqual(expect.arrayContaining([
    expect.objectContaining({ src: '/avenize-app-icon.svg', type: 'image/svg+xml', sizes: 'any', purpose: 'any maskable' }),
  ]))
})

test('download page uses same-origin CSS and JavaScript compatible with the strict CSP', async ({ page }) => {
  await page.goto('/download/')
  await expect(page.locator('link[rel="stylesheet"][href="/download/download.css"]')).toHaveCount(1)
  await expect(page.locator('script[src="/download/download.js"]')).toHaveCount(1)
})
