#!/usr/bin/env node
/**
 * check_security_gate_wiring.mjs — fail the build if a security gate is dead.
 *
 * The defect class this exists for: a security check that is committed but
 * never invoked. It looks like coverage (the file is present, the repo "has" a
 * recommendation-RPC contract check) while enforcing nothing. The repository
 * has already been bitten by the general form of this ("a gate that does not
 * run is not a gate"), and a live example was found: an orphan script that
 * checked a superseded migration, produced a false `REQUIRES_HARDENING`
 * verdict, and always exited 0.
 *
 * Every file in `scripts/security/` must be one of:
 *   - WIRED  — invoked by an enforced path (package.json, a workflow, or
 *              scripts/verify-local-ci.sh);
 *   - HELPER — imported by another script or a test (a module, not a gate);
 *   - ORPHAN — neither. An orphan is a failure: either wire it up, delete it,
 *              or record it in ALLOWED_ORPHANS with a reason.
 *
 * Usage:
 *   node scripts/check_security_gate_wiring.mjs
 *   node scripts/check_security_gate_wiring.mjs --json
 *
 * Exit codes: 0 = every gate is wired or a helper; 1 = at least one orphan.
 */
import { readFileSync, readdirSync, statSync, existsSync } from 'node:fs'
import { join, resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..')

// Orphans that are deliberate, each with a reason. Keep this empty unless a
// genuinely standalone script is justified; an entry here is a promise that
// something else covers the check.
const ALLOWED_ORPHANS = new Map([
  // ['some-script.mjs', 'reason it is intentionally standalone'],
])

/** Recursively collect files under `dir`, returning paths relative to `root`. */
function walk(dir, root, out = []) {
  let entries
  try {
    entries = readdirSync(dir)
  } catch {
    return out
  }
  for (const name of entries) {
    const abs = join(dir, name)
    let st
    try {
      st = statSync(abs)
    } catch {
      continue
    }
    if (st.isDirectory()) walk(abs, root, out)
    else out.push(abs.slice(root.length + 1))
  }
  return out
}

/** The enforced paths: a reference here means the gate actually runs. */
function wiredCorpus(root) {
  const parts = []
  for (const rel of ['package.json', 'scripts/verify-local-ci.sh']) {
    const p = join(root, rel)
    if (existsSync(p)) parts.push(readFileSync(p, 'utf8'))
  }
  const wfDir = join(root, '.github', 'workflows')
  if (existsSync(wfDir)) {
    for (const f of readdirSync(wfDir)) {
      if (f.endsWith('.yml') || f.endsWith('.yaml')) {
        parts.push(readFileSync(join(wfDir, f), 'utf8'))
      }
    }
  }
  return parts.join('\n')
}

/** Files that could import a helper module. */
function importSources(root) {
  const rels = []
  for (const dir of ['scripts', 'tests', '.github']) {
    for (const rel of walk(join(root, dir), root)) {
      if (/\.(mjs|cjs|js|ts|mts|cts|py|yml|yaml)$/.test(rel)) rels.push(rel)
    }
  }
  return rels
}

/**
 * Classify every script in `<root>/scripts/security/`.
 * Pure with respect to the filesystem passed in, so tests can point it at a
 * fixture directory.
 */
export function classifySecurityGates(root = ROOT) {
  const secDir = join(root, 'scripts', 'security')
  const gates = existsSync(secDir)
    ? readdirSync(secDir).filter((f) => /\.(mjs|cjs|js|py)$/.test(f))
    : []
  const corpus = wiredCorpus(root)
  const sources = importSources(root)

  const wired = []
  const helpers = []
  const orphans = []

  for (const name of gates) {
    if (corpus.includes(name)) {
      wired.push(name)
      continue
    }
    // Helper: imported by another script or a test.
    let imported = false
    for (const rel of sources) {
      if (rel.endsWith(`security/${name}`)) continue
      let text
      try {
        text = readFileSync(join(root, rel), 'utf8')
      } catch {
        continue
      }
      if (!text.includes(name)) continue
      const importRe = new RegExp(`(?:import|require|from)[^\\n]*${name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}`)
      if (importRe.test(text)) {
        imported = true
        break
      }
    }
    if (imported) helpers.push(name)
    else orphans.push(name)
  }

  const allowed = orphans.filter((o) => ALLOWED_ORPHANS.has(o))
  const failing = orphans.filter((o) => !ALLOWED_ORPHANS.has(o))
  return { wired, helpers, orphans, allowed, failing }
}

function main() {
  const json = process.argv.includes('--json')
  // --root <dir> lets tests (and callers) point the classifier at a fixture
  // tree instead of the repository the script lives in.
  const rootArg = process.argv.indexOf('--root')
  const root = rootArg !== -1 && process.argv[rootArg + 1] ? resolve(process.argv[rootArg + 1]) : ROOT
  const { wired, helpers, orphans, allowed, failing } = classifySecurityGates(root)

  if (json) {
    console.log(JSON.stringify({ gate: 'SECURITY_GATE_WIRING', wired, helpers, orphans, allowed, failing }, null, 2))
  } else {
    console.log('Security gate wiring')
    console.log('────────────────────')
    console.log(`wired   : ${wired.length}`)
    console.log(`helpers : ${helpers.length}`)
    console.log(`orphans : ${orphans.length}${allowed.length ? ` (${allowed.length} allow-listed)` : ''}`)
  }

  if (failing.length) {
    if (!json) {
      console.error('\nFAIL — security scripts that are never invoked:')
      for (const o of failing) console.error(`  - scripts/security/${o}`)
      console.error('\nWire it into package.json / a workflow / scripts/verify-local-ci.sh,')
      console.error('delete it, or record it in ALLOWED_ORPHANS with a reason.')
    }
    process.exit(1)
  }

  if (!json) console.log('\nRESULT: PASS — every security gate is wired or a helper.')
  process.exit(0)
}

if (import.meta.url === `file://${process.argv[1]}`) main()
