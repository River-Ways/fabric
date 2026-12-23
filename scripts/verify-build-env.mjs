#!/usr/bin/env node
/**
 * Fails the build when the Supabase configuration is missing or a placeholder.
 *
 * Why: the application used to fall back to placeholder credentials, so a build
 * with no configuration produced a deployable-looking artifact that connected to
 * nothing. A configuration error must stop the build, not surface when a browser
 * loads the app.
 *
 * VITE_ALLOW_PLACEHOLDER_SUPABASE=1 exists only for local UI work. An artifact
 * built that way still carries the placeholder and is rejected by
 * verify:cloudflare-build, so it cannot reach production.
 */
const ALLOW = process.env.VITE_ALLOW_PLACEHOLDER_SUPABASE === '1'
const url = (process.env.VITE_SUPABASE_URL ?? '').trim()
const key = (process.env.VITE_SUPABASE_ANON_KEY ?? '').trim()

const problems = []
if (!url) problems.push('VITE_SUPABASE_URL is not set')
if (!key) problems.push('VITE_SUPABASE_ANON_KEY is not set')
if (url && url.includes('placeholder')) problems.push('VITE_SUPABASE_URL is a placeholder value')
if (key && key.includes('placeholder')) problems.push('VITE_SUPABASE_ANON_KEY is a placeholder value')
if (url && !url.includes('placeholder') && !/^https:\/\/[a-z0-9]{15,25}\.supabase\.co\/?$/.test(url)) {
  problems.push('VITE_SUPABASE_URL is not a Supabase project URL')
}

if (problems.length === 0) {
  console.log('Build environment OK: Supabase configuration present.')
  process.exit(0)
}

if (ALLOW) {
  console.warn(`WARN: building without Supabase configuration: ${problems.join('; ')}.`)
  console.warn('Continuing because VITE_ALLOW_PLACEHOLDER_SUPABASE=1 (local UI work only).')
  console.warn('This artifact carries placeholder configuration and must never be deployed.')
  process.exit(0)
}

console.error(`Cannot build: ${problems.join('; ')}.`)
console.error('Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY for the build.')
console.error('For local UI work only: VITE_ALLOW_PLACEHOLDER_SUPABASE=1')
process.exit(1)
