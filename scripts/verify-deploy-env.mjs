#!/usr/bin/env node
/**
 * Preflight for production and isolated-preview builds.
 *
 * Production reads VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY.
 * Preview requires the dedicated VITE_SUPABASE_PREVIEW_URL /
 * VITE_SUPABASE_PREVIEW_ANON_KEY environment secrets and verifies that the
 * generic Vite build variables are mapped to those exact preview values.
 *
 * REQUIRE_DEPLOY_ENV=1 makes missing or malformed values fatal.
 */

const REQUIRE = process.env.REQUIRE_DEPLOY_ENV === '1'
const target = process.env.DEPLOY_ENV === 'preview' ? 'preview' : 'production'
const sourceNames = target === 'preview'
  ? { url: 'VITE_SUPABASE_PREVIEW_URL', key: 'VITE_SUPABASE_PREVIEW_ANON_KEY' }
  : { url: 'VITE_SUPABASE_URL', key: 'VITE_SUPABASE_ANON_KEY' }

const REQUIRED = {
  [sourceNames.url]: {
    test: (v) => /^https:\/\/[a-z0-9]{15,}\.supabase\.co$/.test(v),
    why: 'the client must target an isolated Supabase project for this build',
  },
  [sourceNames.key]: {
    test: (v) => /^sb_(?:publishable|anon)_[A-Za-z0-9_-]{10,}$/.test(v) || /^eyJ[A-Za-z0-9_-]{20,}\./.test(v),
    why: 'the client requires a publishable/anon key for the selected Supabase project',
  },
}

const problems = []
const values = {}

for (const [name, rule] of Object.entries(REQUIRED)) {
  const value = (process.env[name] ?? '').trim()
  values[name] = value
  if (!value) {
    problems.push(`${name} is not set — ${rule.why}`)
    continue
  }
  if (value.toLowerCase().includes('placeholder.supabase.co') || /^YOUR_|REPLACE_|_HERE$|^changeme$/i.test(value)) {
    problems.push(`${name} is still a placeholder value — ${rule.why}`)
    continue
  }
  if (!rule.test(value)) {
    problems.push(`${name} is malformed — ${rule.why}`)
  }
}

if (target === 'preview') {
  // Vite only inlines the generic names. Prove they are mapped from the
  // dedicated preview secrets, never from the production repository secrets.
  if ((process.env.VITE_SUPABASE_URL ?? '').trim() !== values.VITE_SUPABASE_PREVIEW_URL) {
    problems.push('VITE_SUPABASE_URL must equal VITE_SUPABASE_PREVIEW_URL for preview builds')
  }
  if ((process.env.VITE_SUPABASE_ANON_KEY ?? '').trim() !== values.VITE_SUPABASE_PREVIEW_ANON_KEY) {
    problems.push('VITE_SUPABASE_ANON_KEY must equal VITE_SUPABASE_PREVIEW_ANON_KEY for preview builds')
  }
  const productionUrl = (process.env.VITE_SUPABASE_PRODUCTION_URL ?? '').trim()
  if (!productionUrl) {
    problems.push('VITE_SUPABASE_PRODUCTION_URL is required to prove preview isolation')
  } else if (productionUrl === values.VITE_SUPABASE_PREVIEW_URL) {
    problems.push('Preview Supabase URL must not equal the production Supabase URL')
  }
} else {
  const url = values.VITE_SUPABASE_URL ?? ''
  if (url && /localhost|127\.0\.0\.1|example\.supabase\.co/.test(url)) {
    problems.push(`VITE_SUPABASE_URL points at ${url} — not a production project`)
  }
}

if (problems.length === 0) {
  console.log(`Deploy environment preflight passed (${target}).`)
  process.exit(0)
}

const level = REQUIRE ? 'FAIL' : 'WARN'
for (const problem of problems) console.error(`${level}: ${problem}`)
if (REQUIRE) {
  console.error(`\\nThe ${target} build environment is incomplete. Configure the required GitHub Environment secrets; do not fall back to production credentials for a preview.`)
  process.exit(1)
}
console.error('\\nWARN: continuing because REQUIRE_DEPLOY_ENV is not set (local/build-only context).')
