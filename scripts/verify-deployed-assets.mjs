#!/usr/bin/env node
/**
 * Prove what production is actually serving.
 *
 * Entering build variables is not proof of resolution. This fetches the
 * deployed entry bundle, follows it to the Supabase client chunk, and asserts
 * the chunk carries a real project URL rather than the placeholder.
 *
 *   node scripts/verify-deployed-assets.mjs https://app.avenize.com
 *
 * Exit 0 = PASS, 1 = FAIL (the deployed app cannot reach its database).
 * Never prints key values: only whether a URL is present and which host.
 */
const BASE = (process.argv[2] || 'https://app.avenize.com').replace(/\/$/, '')
const results = []
const check = (name, ok, detail) => {
  results.push(ok)
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? ` — ${detail}` : ''}`)
}

async function text(url) {
  const response = await fetch(url, { redirect: 'follow' })
  if (!response.ok) throw new Error(`${url} → HTTP ${response.status}`)
  return response.text()
}

try {
  const html = await text(`${BASE}/`)
  const entry = (html.match(/\/assets\/index-[A-Za-z0-9_-]+\.js/) || [])[0]
  check('entry bundle is referenced', Boolean(entry), entry || 'not found')
  if (!entry) throw new Error('no entry bundle in the HTML shell')

  const entrySource = await text(`${BASE}${entry}`)
  const chunk = (entrySource.match(/assets\/supabase-[A-Za-z0-9_-]+\.js/) || [])[0]
  check('Supabase client chunk is referenced', Boolean(chunk), chunk || 'not found')
  if (!chunk) throw new Error('entry bundle does not reference a supabase chunk')

  const chunkSource = await text(`${BASE}/${chunk}`)
  const project = (chunkSource.match(/https:\/\/[a-z0-9]{15,}\.supabase\.co/) || [])[0]
  const placeholder = /placeholder\.supabase\.co/.test(chunkSource)

  check('deployed chunk has no placeholder host', !placeholder, placeholder ? 'placeholder.supabase.co present' : 'clean')
  check('deployed chunk carries a project URL', Boolean(project) && !placeholder, project ? new URL(project).host : 'absent')

  const failed = results.filter((ok) => !ok).length
  console.log(`\n${results.length - failed}/${results.length} checks passed`)
  if (failed) {
    console.log('\nThe deployed application cannot reach its database.')
    console.log('See docs/operations/CLOUDFLARE_PRODUCTION_BUILD_CONFIGURATION_2026-12-18.md')
  }
  process.exit(failed ? 1 : 0)
} catch (error) {
  console.error(`FAIL: ${error.message}`)
  process.exit(1)
}
