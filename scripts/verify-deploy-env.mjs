#!/usr/bin/env node
/**
 * Preflight for a production deploy: fail clearly and early when a required
 * build-time variable is missing or malformed.
 *
 * `verify:cloudflare-build` proves the artifact afterwards, which is the
 * authoritative check, but it only runs once the whole build has been paid for
 * and it reports in terms of the bundle. This runs before the build so the
 * operator sees which variable is missing and why it matters.
 *
 * Scope: build-time variables that Vite inlines. These are publishable values —
 * the anon/publishable key is designed to ship in the client, and RLS is the
 * boundary — so nothing here is a secret. Server-only secrets (service-role key,
 * Paystack/Resend secrets) belong to Supabase Edge functions and are
 * deliberately not inspected here.
 *
 * Usage:
 *   node scripts/verify-deploy-env.mjs            # warn-only (local dev)
 *   REQUIRE_DEPLOY_ENV=1 node scripts/verify-deploy-env.mjs   # fail on problems
 */

const REQUIRE = process.env.REQUIRE_DEPLOY_ENV === '1'

// name -> { test, why }
const REQUIRED = {
  VITE_SUPABASE_URL: {
    test: (v) => /^https:\/\/[a-z0-9]{15,}\.supabase\.co$/.test(v),
    why: 'the client cannot reach the database without it; the build falls back to placeholder.supabase.co',
  },
  VITE_SUPABASE_ANON_KEY: {
    test: (v) => /^sb_(?:publishable|anon)_[A-Za-z0-9_-]{10,}$/.test(v) || /^eyJ[A-Za-z0-9_-]{20,}\./.test(v),
    why: 'no request can be authorized without it',
  },
}

const REQUIRE_PREVIEW_ISOLATION = process.env.REQUIRE_PREVIEW_ISOLATION === '1'

const problems = []

for (const [name, rule] of Object.entries(REQUIRED)) {
  const value = (process.env[name] ?? '').trim()
  if (!value) {
    problems.push(`${name} is not set — ${rule.why}`)
    continue
  }
  if (/^YOUR_|REPLACE_|_HERE$|^changeme$/i.test(value)) {
    problems.push(`${name} is still a placeholder value — ${rule.why}`)
    continue
  }
  if (!rule.test(value)) {
    problems.push(`${name} is malformed (expected the production shape) — ${rule.why}`)
  }
}

if (REQUIRE_PREVIEW_ISOLATION) {
  const previewRef = (process.env.PREVIEW_SUPABASE_PROJECT_REF ?? '').trim()
  const productionRef = (process.env.PRODUCTION_SUPABASE_PROJECT_REF ?? '').trim()

  if (!/^[a-z0-9]{15,}$/.test(previewRef)) {
    problems.push('PREVIEW_SUPABASE_PROJECT_REF is missing or malformed — Preview must target a dedicated Supabase project')
  }
  if (!/^[a-z0-9]{15,}$/.test(productionRef)) {
    problems.push('PRODUCTION_SUPABASE_PROJECT_REF is missing or malformed — production identity is required to prove Preview isolation')
  }
  if (previewRef && productionRef && previewRef === productionRef) {
    problems.push('Preview and production Supabase project refs must be different')
  }

  const previewUrl = (process.env.VITE_SUPABASE_URL ?? '').trim()
  if (previewRef && previewUrl && previewUrl !== `https://${previewRef}.supabase.co`) {
    problems.push('VITE_SUPABASE_URL does not match PREVIEW_SUPABASE_PROJECT_REF — refusing a cross-environment Preview build')
  }
}

// A non-empty URL that is not the production project is a real hazard: the app
// would run against the wrong database and still look healthy.
const url = (process.env.VITE_SUPABASE_URL ?? '').trim()
if (url && /localhost|127\.0\.0\.1|example\.supabase\.co/.test(url)) {
  problems.push(`VITE_SUPABASE_URL points at ${url} — not a production project`)
}

if (problems.length === 0) {
  console.log('Deploy environment preflight passed (VITE_SUPABASE_URL, VITE_SUPABASE_ANON_KEY).')
  process.exit(0)
}

const level = REQUIRE ? 'FAIL' : 'WARN'
for (const problem of problems) console.error(`${level}: ${problem}`)
if (REQUIRE) {
  console.error(
    '\nThe deploy environment is incomplete. Set the variables above on the deploy job, ' +
      'or the published application will connect to placeholder.supabase.co.'
  )
  process.exit(1)
}
console.error('\nWARN: continuing because REQUIRE_DEPLOY_ENV is not set (local/build-only context).')
