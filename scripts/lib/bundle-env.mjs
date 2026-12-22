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
 * Inspect JavaScript source text. Same observations as inspectBundle, for
 * callers that hold the code rather than a directory — the live verifier
 * downloads the published chunks, and a deployment can be published by a path
 * that never ran the local artifact check (Cloudflare Workers Builds, for one).
 */
export function inspectSources(sources) {
  const projectUrls = new Set()
  let sawKey = false
  let placeholderRefs = 0

  for (const { code } of sources) {
    for (const match of code.match(PROJECT_URL) ?? []) projectUrls.add(match)
    if (PUBLISHABLE_KEY.test(code)) sawKey = true
    placeholderRefs += code.split(PLACEHOLDER).length - 1
  }

  return { projectUrls: [...projectUrls], sawKey, placeholderRefs }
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

  const observed = inspectSources(
    files.map((file) => ({ name: file, code: readFileSync(file, 'utf8') }))
  )

  return { ok: true, files, ...observed }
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
