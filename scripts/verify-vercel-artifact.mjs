#!/usr/bin/env node
/**
 * Vercel-only post-build artifact check.
 *
 * Vercel sets VERCEL=1 in its build environment. Local builds and generic CI
 * can still run without production browser credentials, while every Vercel
 * artifact must prove that Vite embedded a real Supabase project and key.
 */
import { access, readFile } from 'node:fs/promises'
import { inspectBundle, bundleProblems, PLACEHOLDER } from './lib/bundle-env.mjs'

if (process.env.VERCEL !== '1') {
  console.log('Skip Vercel artifact verification outside the Vercel build environment.')
  process.exit(0)
}

const failures = []
const requiredFiles = ['dist/index.html', 'dist/marketing/index.html', 'dist/pricing/index.html', 'dist/marketing-consent.js', 'dist/marketing-consent.css', 'dist/discovery.css', 'dist/marketing-home.js', 'dist/download/index.html', 'dist/download.js', 'dist/download.css', 'dist/delete-account.html', 'dist/delete-account.css']
const pixelId = (process.env.VITE_META_PIXEL_ID ?? '').trim()
if (!/^\d{6,20}$/.test(pixelId)) failures.push('VITE_META_PIXEL_ID is missing or malformed in the Vercel build environment')

for (const file of requiredFiles) {
  try {
    await access(file)
  } catch {
    failures.push(`required Vercel artifact is missing: ${file}`)
  }
}

for (const file of ['dist/marketing/index.html', 'dist/pricing/index.html', 'dist/download/index.html', 'dist/delete-account.html']) {
  try {
    const html = await readFile(file, 'utf8')
    const routeAssetsMissing =
      (file === 'dist/marketing/index.html' && !html.includes('/marketing-home.js')) ||
      (file === 'dist/download/index.html' && (!html.includes('/download.js') || !html.includes('/download.css'))) ||
      (file === 'dist/delete-account.html' && !html.includes('/delete-account.css'))
    // JSON-LD is a non-executable structured-data block, not inline JavaScript.
    // Continue rejecting executable inline scripts and inline styles under CSP.
    const executableInlineScript = /<script\b(?![^>]*\bsrc=)(?![^>]*\btype=["']application\/ld\+json["'])[^>]*>/i.test(html)
    const inlineStyle = /<style\b/i.test(html)
    if (!html.includes('name="theme-color" content="#12372A"') || !html.includes('name="meta-pixel-id"') || !html.includes(pixelId) || !html.includes('/marketing-consent.js') || !html.includes('/marketing-consent.css') || routeAssetsMissing) {
      failures.push('static public page is missing consent/route assets or Pixel metadata: ' + file)
    }
    if (executableInlineScript || inlineStyle) {
      failures.push('static public page contains executable inline script or inline style blocked by the production CSP: ' + file)
    }
  } catch { /* required-file check reports missing output */ }
}
const bundle = inspectBundle('dist/assets')
if (!bundle.ok) {
  failures.push(`cannot inspect Vercel bundle (${bundle.reason})`)
} else {
  failures.push(...bundleProblems(bundle))
  if (bundle.placeholderRefs > 0) {
    failures.push(`bundle still references ${PLACEHOLDER} (${bundle.placeholderRefs} occurrence(s))`)
  }
  if (bundle.projectUrls.length > 1) {
    failures.push('bundle contains more than one Supabase project URL')
  }
  if (!bundle.sawKey) {
    failures.push('bundle does not contain a Supabase anon/publishable key')
  }
  if (pixelId && !await Promise.any(bundle.files.map(async (file) => (await readFile(file, 'utf8')).includes(pixelId) ? true : Promise.reject(new Error('not found')))).catch(() => false)) {
    failures.push('built JavaScript does not contain the configured Meta Pixel ID')
  }
}

if (failures.length) {
  for (const failure of failures) console.error(`FAIL: ${failure}`)
  console.error('Vercel artifact rejected; no preview or production deployment should be published.')
  process.exit(1)
}

console.log('PASS: Vercel artifact contains the configured Supabase project and publishable key.')
console.log('PASS: no placeholder Supabase endpoint remains in the built bundle.')
console.log('PASS: app shell and public marketing entrypoints are present.')
