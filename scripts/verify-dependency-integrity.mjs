#!/usr/bin/env node
/**
 * Dependency integrity gate.
 *
 * Guards the failure class that broke the Cloudflare build: `package.json`
 * losing a real dependency while the lockfile still declared it, so `npm ci`
 * installed a tree that could not compile. Three independent checks:
 *
 *   1. lockfile <-> package.json parity (both directions)
 *   2. every bare import in source resolves to a declared dependency
 *   3. build-critical packages are declared, not merely hoisted
 *
 * Check 3 exists because hoisting hides deletions: `vite` and `tailwindcss`
 * were absent from package.json yet still present in node_modules (pulled in
 * transitively), so nothing failed until a dependent package's tree shifted.
 */
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join, extname, relative } from 'node:path'

const ROOT = process.cwd()
const pkg = JSON.parse(readFileSync(join(ROOT, 'package.json'), 'utf8'))
const lock = JSON.parse(readFileSync(join(ROOT, 'package-lock.json'), 'utf8'))

const declared = {
  ...(pkg.dependencies ?? {}),
  ...(pkg.devDependencies ?? {}),
}
const lockRoot = {
  ...(lock.packages?.['']?.dependencies ?? {}),
  ...(lock.packages?.['']?.devDependencies ?? {}),
}

const failures = []

// 1. lockfile <-> package.json parity
for (const name of Object.keys(lockRoot)) {
  if (!(name in declared)) {
    failures.push(
      `lockfile declares "${name}" but package.json does not — ` +
        `run "npm install" so the lockfile matches the manifest`,
    )
  }
}
for (const name of Object.keys(declared)) {
  if (!(name in lockRoot)) {
    failures.push(
      `package.json declares "${name}" but the lockfile does not — ` +
        `the lockfile is stale; run "npm install"`,
    )
  }
}

// 2. bare imports must be declared
const SKIP_DIRS = new Set([
  'node_modules', 'dist', 'dist-ssr', '.git', 'coverage',
  'playwright-report', 'test-results', '.vite', 'android', 'ios',
])
// Bare specifiers that are never npm packages.
const NOT_A_PACKAGE = new Set(['fs', 'path', 'crypto', 'https:', 'http:', 'url', 'os', 'util', 'events', 'stream', 'child_process', 'zlib', 'assert', 'buffer', 'npm:@simplewebauthn'])
// Intentionally not in package.json: installed on demand by the workflow that
// needs it (see .github/workflows/launch-performance.yml and
// performance-certification.yml), so it stays out of the production dependency
// tree.
// Serverless Chromium is downloaded only by branch-preview measurement scripts; it is not part of the application bundle.
const INTENTIONALLY_UNDECLARED = new Set(['rollup-plugin-visualizer', 'k6', '@sparticuz/chromium'])

const IMPORT_RE = /(?:^|\s)(?:import|export)\s+(?:[^'"]*?\sfrom\s+)?['"]([^'"]+)['"]|import\(\s*['"]([^'"]+)['"]\s*\)|require\(\s*['"]([^'"]+)['"]\s*\)/gm

function walk(dir) {
  const out = []
  for (const entry of readdirSync(dir)) {
    if (SKIP_DIRS.has(entry)) continue
    const full = join(dir, entry)
    const st = statSync(full)
    if (st.isDirectory()) out.push(...walk(full))
    else if (['.ts', '.tsx', '.mjs', '.js', '.jsx'].includes(extname(full))) out.push(full)
  }
  return out
}

const undeclared = new Map()
for (const file of walk(ROOT)) {
  const rel = relative(ROOT, file)
  // generated/vendored public assets, not authored source
  if (rel.startsWith('public/')) continue
  // Deno edge functions resolve npm:/jsr: specifiers with their own toolchain
  if (rel.startsWith('supabase/functions/')) continue
  const src = readFileSync(file, 'utf8')
  for (const m of src.matchAll(IMPORT_RE)) {
    const spec = m[1] ?? m[2] ?? m[3]
    if (!spec || spec.startsWith('.') || spec.startsWith('@/')) continue
    if (spec.startsWith('node:') || spec.startsWith('virtual:')) continue
    // absolute URLs embedded in strings, not module specifiers
    if (/^[a-z][a-z0-9+.-]*:/i.test(spec)) continue
    if (NOT_A_PACKAGE.has(spec)) continue
    const parts = spec.split('/')
    const name = spec.startsWith('@') ? parts.slice(0, 2).join('/') : parts[0]
    if (name in declared) continue
    if (INTENTIONALLY_UNDECLARED.has(name)) continue
    if (!undeclared.has(name)) undeclared.set(name, [])
    undeclared.get(name).push(rel)
  }
}

// A bare import is an error when it cannot be resolved at all (the build is
// already broken). When it resolves only via hoisting it is a latent risk:
// it works today but disappears if the parent dependency's tree changes.
const warnings = []
for (const [name, files] of [...undeclared].sort()) {
  const where = `${files.slice(0, 3).join(', ')}${files.length > 3 ? ', …' : ''}`
  let resolvable = false
  try {
    statSync(join(ROOT, 'node_modules', ...name.split('/')))
    resolvable = true
  } catch {
    resolvable = false
  }
  if (resolvable) {
    warnings.push(
      `"${name}" is imported but not declared (currently satisfied transitively) — ${where}`,
    )
  } else {
    failures.push(`"${name}" is imported but not declared and not installed — ${where}`)
  }
}

// 3. build-critical packages must be declared
const BUILD_CRITICAL = ['vite', '@vitejs/plugin-react', 'tailwindcss', 'typescript']
for (const name of BUILD_CRITICAL) {
  if (!(name in declared)) {
    failures.push(
      `build-critical package "${name}" is not declared in package.json ` +
        `(it may be hoisted transitively today, but the build must not depend on that)`,
    )
  }
}

if (failures.length > 0) {
  console.error('Dependency integrity check FAILED:\n')
  for (const f of failures) console.error(`  ✗ ${f}`)
  console.error(`\n${failures.length} problem(s) found.`)
  process.exit(1)
}

if (warnings.length > 0) {
  console.warn('Dependency integrity warnings (not fatal):\n')
  for (const w of warnings) console.warn(`  ! ${w}`)
  console.warn('')
}

console.log(
  `Dependency integrity OK: ${Object.keys(declared).length} declared packages, ` +
    `lockfile in sync, all bare imports resolved.`,
)
