import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join } from 'node:path'

/**
 * Shared reader for the deployed bundle's Supabase configuration.
 *
 * Vite inlines import.meta.env at build time. When VITE_SUPABASE_URL /
 * VITE_SUPABASE_ANON_KEY are absent, src/lib/supabase.ts silently falls back to
 * https://placeholder.supabase.co: the build still succeeds and the artifact
 * launches, connects to nothing, and reports no error a user can act on.
 *
 * The web (Cloudflare) and native paths both need to reject that artifact, so
 * the detection lives here once rather than being reimplemented per caller.
 *
 * Supabase client keys may be modern sb_publishable_/sb_anon_ values or legacy
 * JWT anon keys. Legacy JWTs are accepted only when their decoded payload says
 * iss=supabase and role=anon. Service-role JWTs and sb_secret_ keys are rejected.
 */

export const PLACEHOLDER = 'placeholder.supabase.co'
export const PROJECT_URL = /https:\/\/[a-z0-9]{15,}\.supabase\.co/g
export const PUBLISHABLE_KEY = /sb_(?:publishable|anon)_[A-Za-z0-9_-]{10,}/
export const SECRET_KEY = /sb_secret_[A-Za-z0-9_-]{10,}/
const LEGACY_JWT = /eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g

function legacyJwtPayload(value) {
  if (typeof value !== 'string') return null
  const parts = value.split('.')
  if (parts.length !== 3) return null
  try {
    const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'))
    return payload && typeof payload === 'object' ? payload : null
  } catch {
    return null
  }
}

export function isPublishableAnonKey(value) {
  if (typeof value !== 'string') return false
  if (PUBLISHABLE_KEY.test(value)) return true
  const payload = legacyJwtPayload(value)
  return payload?.iss === 'supabase' && payload?.role === 'anon'
}

export function isServiceRoleKey(value) {
  if (typeof value !== 'string') return false
  if (SECRET_KEY.test(value)) return true
  const payload = legacyJwtPayload(value)
  return payload?.iss === 'supabase' && payload?.role === 'service_role'
}

export function legacyJwtProjectRef(value) {
  const payload = legacyJwtPayload(value)
  return payload?.iss === 'supabase' && typeof payload?.ref === 'string' ? payload.ref : ''
}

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
  const legacyJwtProjectRefs = new Set()
  let sawKey = false
  let serviceRoleKeyPresent = false
  let placeholderRefs = 0

  for (const file of files) {
    const code = readFileSync(file, 'utf8')
    for (const match of code.match(PROJECT_URL) ?? []) projectUrls.add(match)
    if (PUBLISHABLE_KEY.test(code)) sawKey = true
    if (SECRET_KEY.test(code)) serviceRoleKeyPresent = true

    for (const match of code.matchAll(LEGACY_JWT)) {
      const payload = legacyJwtPayload(match[0])
      if (payload?.iss !== 'supabase') continue
      if (payload.role === 'anon') {
        sawKey = true
        if (typeof payload.ref === 'string') legacyJwtProjectRefs.add(payload.ref)
      }
      if (payload.role === 'service_role') serviceRoleKeyPresent = true
    }

    placeholderRefs += code.split(PLACEHOLDER).length - 1
  }

  return {
    ok: true,
    files,
    projectUrls: [...projectUrls],
    legacyJwtProjectRefs: [...legacyJwtProjectRefs],
    sawKey,
    serviceRoleKeyPresent,
    placeholderRefs,
  }
}

/**
 * The problems that make an artifact unable to connect, described in terms of
 * the build variable that caused each one.
 */
export function bundleProblems({ projectUrls, legacyJwtProjectRefs = [], sawKey, serviceRoleKeyPresent = false }) {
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
    problems.push('no publishable/anon key found — VITE_SUPABASE_PUBLISHABLE_KEY (or legacy VITE_SUPABASE_ANON_KEY) was not set at build time')
  }
  if (serviceRoleKeyPresent) {
    problems.push('a service_role JWT or sb_secret_ key was found in the client bundle — never ship server credentials')
  }
  if (legacyJwtProjectRefs.length > 0 && projectUrls.length > 0) {
    const urlRefs = new Set(projectUrls.map((url) => new URL(url).hostname.split('.')[0]))
    if (legacyJwtProjectRefs.some((ref) => !urlRefs.has(ref))) {
      problems.push('legacy anon JWT project ref does not match the embedded Supabase project URL')
    }
  }
  return problems
}
