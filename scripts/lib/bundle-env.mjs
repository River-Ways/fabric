import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join } from 'node:path'

/**
 * Shared reader for the deployed bundle's Supabase configuration.
 *
 * Vite inlines `import.meta.env` at build time. When VITE_SUPABASE_URL /
 * VITE_SUPABASE_ANON_KEY are absent, src/lib/supabase.ts silently falls back to
 * https://placeholder.supabase.co: the build still succeeds and the artifact
 * launches, connects to nothing, and reports no error a user can act on.
 *
 * The web (Cloudflare) and native paths both need to reject that artifact, so
 * the detection lives here once rather than being reimplemented per caller.
 *
 * These are publishable values. The anon/publishable key is designed to ship in
 * the client bundle — RLS is the boundary — so this asserts presence, never
 * secrecy.
 */

export const PLACEHOLDER = 'placeholder.supabase.co'
export const PROJECT_URL = /https:\/\/[a-z0-9]{15,}\.supabase\.co/g
export const PUBLISHABLE_KEY = /sb_(?:publishable|anon)_[A-Za-z0-9_-]{10,}/

/** Every JavaScript file under a directory, recursively. */
export function walkJs(dir) {
  const out = []
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry)
    if (statSync(full).isDirectory()) out.push(...walkJs(full))
    else if (full.endsWith('.js')) out.push(full)
  }
  return out
}

/**
 * Inspect the built bundle. Returns the raw observations; deciding whether they
 * are acceptable belongs to the caller, because the native and web paths embed
 * the same values but report the problem differently.
 */
export function inspectBundle(assetsDir) {
  let files
  try {
    files = walkJs(assetsDir)
  } catch {
    return { ok: false, reason: `missing:${assetsDir}` }
  }
  if (files.length === 0) return { ok: false, reason: `empty:${assetsDir}` }

  const projectUrls = new Set()
  let sawKey = false
  let placeholderRefs = 0

  for (const file of files) {
    const code = readFileSync(file, 'utf8')
    for (const match of code.match(PROJECT_URL) ?? []) projectUrls.add(match)
    if (PUBLISHABLE_KEY.test(code)) sawKey = true
    placeholderRefs += code.split(PLACEHOLDER).length - 1
  }

  return { ok: true, files, projectUrls: [...projectUrls], sawKey, placeholderRefs }
}

/**
 * The problems that make an artifact unable to connect, described in terms of
 * the build variable that caused each one.
 */
export function bundleProblems({ projectUrls, sawKey }) {
  const problems = []
  if (projectUrls.length === 0) {
    problems.push(
      `no Supabase project URL found — VITE_SUPABASE_URL was not set at build time ` +
        `(the app would embed the ${PLACEHOLDER} fallback)`
    )
  }
  if (projectUrls.length > 1) {
    problems.push(`multiple Supabase project URLs embedded: ${projectUrls.join(', ')}`)
  }
  if (!sawKey) {
    problems.push('no publishable/anon key found — VITE_SUPABASE_ANON_KEY was not set at build time')
  }
  return problems
}

/**
 * Environments where Cloudflare builds and publishes the artifact itself
 * (Workers Builds / Pages). Those builds run the repository's `build` script
 * directly, so they never pass through `deploy:cloudflare` and therefore never
 * met `verify-cloudflare-build`. That is how an unconfigured bundle reached
 * production while every guarded path stayed green.
 */
export const PUBLISHING_ENVIRONMENTS = ['PUBLISHING', 'WORKERS_CI', 'CF_PAGES']

/**
 * The name of the publishing environment, or null for a local/CI build.
 *
 * PUBLISHING=1 is authoritative and must be set by the publisher's build command
 * (`npm run build:cloudflare`). The platform variables are a fallback only: if a
 * publisher omits them, enforcement must not silently disappear, so the release
 * path sets the flag explicitly rather than relying on detection.
 */
export function publishingEnvironment(env = process.env) {
  return PUBLISHING_ENVIRONMENTS.find((name) => Boolean(env[name])) ?? null
}

/**
 * Decide whether this build is allowed to be published.
 *
 * Only a publishing environment is gated: an ordinary local or CI build may
 * legitimately run without credentials (tests, Lighthouse, PR previews), so
 * failing those would train people to ignore the check.
 */
export function publishGateProblems(bundle, env = process.env) {
  const publisher = publishingEnvironment(env)
  if (!publisher) return { publisher: null, problems: [] }

  const problems = []
  if (!bundle.ok) {
    problems.push(`cannot inspect the built bundle (${bundle.reason})`)
    return { publisher, problems }
  }

  problems.push(...bundleProblems(bundle))
  if (bundle.placeholderRefs > 0) {
    problems.push(
      `bundle references the ${PLACEHOLDER} fallback ${bundle.placeholderRefs} time(s) — ` +
        `VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY were not supplied to this build`
    )
  }
  return { publisher, problems }
}
