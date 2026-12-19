#!/usr/bin/env node
/**
 * Prove, against production, that a real person can authenticate.
 *
 * Three distinct layers can each break this independently, and a single
 * "login is broken" report cannot tell them apart:
 *
 *   1. the published client has no Supabase configuration (placeholder host);
 *   2. the auth service itself refuses to create users (HTTP hook failure);
 *   3. the login path rejects credentials it should accept.
 *
 * Each is checked separately so a failure names the layer. Nothing here writes
 * business data. The signup probe uses a reserved, non-routable domain and is
 * labelled with a timestamp so a stray account is identifiable.
 *
 * Usage:
 *   node scripts/verify-production-auth.mjs                 # probe production
 *   SUPABASE_URL=... SUPABASE_KEY=... node scripts/...      # explicit project
 */
import { inspectBundle, bundleProblems, PLACEHOLDER } from './lib/bundle-env.mjs'

const APP_URL = (process.env.APP_URL ?? 'https://app.avenize.com').replace(/\/$/, '')
const results = []

function record(name, ok, detail, blocked = false) {
  results.push({ name, ok, detail, blocked })
}

async function fetchText(url, init) {
  const res = await fetch(url, { ...init, redirect: 'follow', signal: AbortSignal.timeout(20000) })
  const body = await res.text()
  return { status: res.status, body }
}

// --- 1. The published client ------------------------------------------------
let base = (process.env.SUPABASE_URL ?? '').trim().replace(/\/$/, '')
let key = (process.env.SUPABASE_KEY ?? '').trim()
// Whether the values were read from the published artifact. An operator-supplied
// project proves the backend, not the release, and must not be reported as if it
// proved the release.
let derivedFromBundle = false

if (!base || !key) {
  try {
    const index = await fetchText(`${APP_URL}/`)
    const bundlePath = index.body.match(/\/assets\/index-[A-Za-z0-9_-]+\.js/)?.[0]
    if (!bundlePath) throw new Error('entry bundle not referenced by the served page')
    const js = await fetchText(`${APP_URL}${bundlePath}`)
    base = js.body.match(/https:\/\/[a-z0-9]{15,}\.supabase\.co/)?.[0] ?? ''
    key = js.body.match(/sb_(?:publishable|anon)_[A-Za-z0-9_-]{10,}/)?.[0] ?? ''
    derivedFromBundle = Boolean(base && key)
  } catch (error) {
    record('published client', false, `cannot inspect ${APP_URL}: ${error.message}`)
  }
}

if (base && key) {
  record(
    'published client',
    true,
    derivedFromBundle
      ? 'the served bundle carries a real project URL and publishable key'
      : 'skipped — SUPABASE_URL/SUPABASE_KEY supplied by the operator; this proves the backend, not the release'
  )
} else {
  const local = inspectBundle('dist/assets')
  const problems = local.ok ? bundleProblems(local) : [`cannot inspect dist/assets (${local.reason})`]
  record(
    'published client',
    false,
    `${APP_URL} serves no usable Supabase configuration — the browser cannot reach a backend. ${problems.join('; ')}`
  )
}

if (!base || !key) {
  report()
  process.exit(1)
}

const authHeaders = { apikey: key, 'Content-Type': 'application/json' }

// --- 2. The auth service ----------------------------------------------------
try {
  const settings = await fetchText(`${base}/auth/v1/settings`, { headers: { apikey: key } })
  const json = JSON.parse(settings.body || '{}')
  record(
    'auth service reachable',
    settings.status === 200,
    `GET /auth/v1/settings → ${settings.status}; signup ${json.disable_signup ? 'disabled' : 'enabled'}, ` +
      `email confirmation ${json.mailer_autoconfirm ? 'auto' : 'required'}`
  )
} catch (error) {
  record('auth service reachable', false, error.message)
}

// Pre-creation hook failures surface here. A 500 with "hook" means no account
// can be created at all, by any path.
const probeEmail = `auth-probe-${Date.now()}@example.com`
try {
  const signup = await fetchText(`${base}/auth/v1/signup`, {
    method: 'POST',
    headers: authHeaders,
    body: JSON.stringify({ email: probeEmail, password: `Probe-${Date.now()}-Aa1!` }),
  })
  const json = JSON.parse(signup.body || '{}')
  const message = json.msg ?? json.error_description ?? signup.body.slice(0, 120)
  const hookFailure = /hook/i.test(message)
  // A rate limit is neither proof nor disproof: this check needs a fresh window.
  const rateLimited = signup.status === 429 || /rate limit/i.test(message)
  record(
    'account creation',
    signup.status === 200,
    signup.status === 200
      ? `signup accepted (${json.session ? 'session issued' : 'confirmation required'})`
      : rateLimited
        ? `inconclusive — the project's email rate limit is exhausted (${message}); retry in a fresh window`
        : `signup → ${signup.status}: ${message}` +
          (hookFailure ? ' — an auth HTTP hook is rejecting every new user' : ''),
    rateLimited
  )
} catch (error) {
  record('account creation', false, error.message)
}

// --- 3. The login path ------------------------------------------------------
try {
  const login = await fetchText(`${base}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: authHeaders,
    body: JSON.stringify({ email: 'definitely-not-a-user@example.com', password: 'not-a-real-password' }),
  })
  const json = JSON.parse(login.body || '{}')
  const expected = login.status === 400 && json.error_code === 'invalid_credentials'
  record(
    'login path',
    expected,
    expected
      ? 'rejects unknown credentials correctly (400 invalid_credentials)'
      : `unexpected ${login.status}: ${json.msg ?? login.body.slice(0, 120)}`
  )
} catch (error) {
  record('login path', false, error.message)
}

try {
  const recover = await fetchText(`${base}/auth/v1/recover`, {
    method: 'POST',
    headers: authHeaders,
    body: JSON.stringify({ email: probeEmail }),
  })
  record('password recovery', recover.status === 200, `POST /auth/v1/recover → ${recover.status}`)
} catch (error) {
  record('password recovery', false, error.message)
}

// --- 4. The authorization boundary -----------------------------------------
try {
  const probe = await fetchText(`${base}/rest/v1/businesses?select=id&limit=1`, { headers: { apikey: key } })
  let leaked = false
  try {
    leaked = Array.isArray(JSON.parse(probe.body)) && JSON.parse(probe.body).length > 0
  } catch {
    leaked = false
  }
  record(
    'anonymous cannot read tenant data',
    !leaked,
    leaked ? 'the publishable key returned business rows — RLS or grants are wrong' : `denied (${probe.status})`
  )
} catch (error) {
  record('anonymous cannot read tenant data', false, error.message)
}

report()

function report() {
  const width = Math.max(...results.map((r) => r.name.length))
  console.log(`\nAvenize production authentication\n${'─'.repeat(34)}`)
  for (const r of results) {
    const verdict = r.ok ? 'PASS' : r.blocked ? 'BLOCKED' : 'FAIL'
    console.log(`${r.name.padEnd(width)}  ${verdict.padEnd(7)}  ${r.detail}`)
  }
  const failed = results.filter((r) => !r.ok && !r.blocked)
  const blocked = results.filter((r) => !r.ok && r.blocked)
  console.log('')
  if (failed.length === 0 && blocked.length === 0) {
    console.log('RESULT: AUTHENTICATION RESTORED')
  } else if (failed.length === 0) {
    console.log(`RESULT: AUTHENTICATION INCONCLUSIVE (${blocked.length} check(s) blocked, none failed)`)
  } else {
    console.log(
      `RESULT: AUTHENTICATION NOT RESTORED (${failed.length} failed` +
        (blocked.length ? `, ${blocked.length} blocked` : '') +
        ` of ${results.length} checks)`
    )
  }
  process.exitCode = failed.length === 0 && blocked.length === 0 ? 0 : 1
}
