import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join } from 'node:path'

/**
 * Shared reader for the deployed bundle's Supabase configuration.
 *
 * Vite inlines `import.meta.env` at build time. The client now fails closed
 * when either required value is absent; this artifact check independently
 * verifies that the published bundle contains one real project URL and a
 * publishable/anon key, and contains no placeholder endpoint.
 *
 * The web and native paths share this check so neither can publish a
 * disconnected artifact.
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
    problems.push('no Supabase project URL found — VITE_SUPABASE_URL was not set at build time')
  }
  if (projectUrls.length > 1) {
    problems.push(`multiple Supabase project URLs embedded: ${projectUrls.join(', ')}`)
  }
  if (!sawKey) {
    problems.push('no publishable/anon key found — VITE_SUPABASE_ANON_KEY was not set at build time')
  }
  return problems
}
