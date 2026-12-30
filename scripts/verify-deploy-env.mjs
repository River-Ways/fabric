#!/usr/bin/env node
/**
 * Preflight for a hosted deploy: fail clearly and early when a required
 * build-time variable is missing or malformed.
 *
 * `verify:cloudflare-build` proves the artifact afterwards, which is the
 * authoritative check, but it only runs once the whole build has been paid for
 * and it reports in terms of the bundle. This runs before the build so the
 * operator sees which variable is missing and why it matters.
 *
 * Scope: build-time variables that Vite inlines. These are publishable values —
 * the anon/publishable key is designed to ship in the client, and RLS is the
 * boundary — so nothing here is a secret. This preflight rejects a service-role
 * key if it is mistakenly supplied as the client anon key; other server-only
 * secrets (Paystack/Resend) belong to Supabase Edge functions and are not read.
 *
 * Usage:
 *   node scripts/verify-deploy-env.mjs            # warn-only (local dev)
 *   REQUIRE_DEPLOY_ENV=1 node scripts/verify-deploy-env.mjs   # fail on problems
 */
import { isPublishableAnonKey, isServiceRoleKey, legacyJwtProjectRef } from './lib/bundle-env.mjs'

const REQUIRE = process.env.REQUIRE_DEPLOY_ENV === '1'

// name -> { test, why }
const REQUIRED = {
  VITE_SUPABASE_URL: {
    test: (v) => /^https:\/\/[a-z0-9]{15,}\.supabase\.co$/.test(v),
    why: 'the client cannot reach the database without it; the build falls back to placeholder.supabase.co',
  },
}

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
    problems.push(`${name} is malformed (expected the hosted project shape) — ${rule.why}`)
  }
}

// Prefer the modern publishable key. Keep the legacy anon variable as a
// backwards-compatible fallback while existing deployment environments migrate.
const publishableKey = (process.env.VITE_SUPABASE_PUBLISHABLE_KEY || process.env.VITE_SUPABASE_ANON_KEY || '').trim()
const publishableKeyName = process.env.VITE_SUPABASE_PUBLISHABLE_KEY?.trim()
  ? 'VITE_SUPABASE_PUBLISHABLE_KEY'
  : 'VITE_SUPABASE_ANON_KEY'
if (!publishableKey) {
  problems.push('VITE_SUPABASE_PUBLISHABLE_KEY (or legacy VITE_SUPABASE_ANON_KEY) is not set — no request can be authorized without it')
} else if (/^YOUR_|REPLACE_|_HERE$|^changeme$/i.test(publishableKey)) {
  problems.push(`${publishableKeyName} is still a placeholder value — no request can be authorized without it`)
} else if (!isPublishableAnonKey(publishableKey) || isServiceRoleKey(publishableKey)) {
  problems.push(`${publishableKeyName} is malformed or server-only — provide a Supabase publishable/anon client key, never a secret/service-role key`)
}

// A non-empty URL that is not the production project is a real hazard: the app
// would run against the wrong database and still look healthy.
const url = (process.env.VITE_SUPABASE_URL ?? '').trim()
const anonKey = publishableKey
const urlProjectRef = (() => { try { return new URL(url).hostname.split('.')[0] } catch { return '' } })()
const anonKeyProjectRef = legacyJwtProjectRef(anonKey)
if (urlProjectRef && anonKeyProjectRef && urlProjectRef !== anonKeyProjectRef) {
  problems.push(`${publishableKeyName} belongs to a different Supabase project than VITE_SUPABASE_URL`)
}
if (url && /localhost|127\.0\.0\.1|example\.supabase\.co/.test(url)) {
  problems.push(`VITE_SUPABASE_URL points at ${url} — not a hosted Supabase project`)
}

if (process.env.REQUIRE_PREVIEW_ISOLATION === '1') {
  const previewRef = (process.env.PREVIEW_SUPABASE_PROJECT_REF ?? '').trim()
  const productionRef = (process.env.PRODUCTION_SUPABASE_PROJECT_REF ?? '').trim()
  let urlRef = ''
  try {
    urlRef = new URL(url).hostname.split('.')[0]
  } catch {
    // The required URL validation above reports malformed or missing values.
  }
  if (!previewRef) problems.push('PREVIEW_SUPABASE_PROJECT_REF is not set — preview isolation cannot be verified')
  if (!productionRef) problems.push('PRODUCTION_SUPABASE_PROJECT_REF is not set — preview isolation cannot be verified')
  if (previewRef && urlRef && previewRef !== urlRef) problems.push('PREVIEW_SUPABASE_PROJECT_REF does not match VITE_SUPABASE_URL')
  if (previewRef && productionRef && previewRef === productionRef) problems.push('Preview and production Supabase project refs must be different')
}

if (problems.length === 0) {
  console.log('Deploy environment preflight passed (VITE_SUPABASE_URL and Supabase publishable client key).')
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
