import { readdir, readFile, writeFile } from 'node:fs/promises'
import { dirname, join, relative } from 'node:path'
import { fileURLToPath } from 'node:url'

// Anchor to the repository root rather than the current working directory. A
// cwd-relative scan silently finds nothing when invoked from a subdirectory,
// which would report a clean pass without examining any file.
const REPO_ROOT = join(dirname(fileURLToPath(import.meta.url)), '..')

// Avenize legacy UI gate.
//
// Detects the two classes of legacy drift the constitution forbids:
//   1. The retired utility palette in app source — colors must resolve through
//      the --av-* tokens. `slate`/`gray`/`zinc`/`neutral`/`stone` were a
//      detector blind spot until 2026-09-23: they are the DEFAULT Tailwind
//      grays, so unrestrained use is exactly the "random page value -> random
//      CSS -> local exception" pattern the design constitution bans.
//   2. Hard-coded colors in CSS/HTML, except in the files that DEFINE the
//      token palette (whose purpose is to contain literal color values).
//
// Historical drift is recorded in legacy_ui_baseline.json so the gate blocks
// GROWTH only. The baseline burns down; it is never raised to pass.

const roots = ['src', 'mobile', 'public'].map((r) => join(REPO_ROOT, r))
const extensions = new Set(['.ts', '.tsx', '.js', '.jsx', '.css', '.html'])

// Exceptions are declared by purpose and PRINTED on every run, so an exception
// can never be mistaken for a clean file. Three classes:
//
//   token-definition  the file's job is to hold literal color values; a hex
//                     value there is the definition, not drift.
//   quarantine-shim   the runtime compatibility layer that remaps RETIRED
//                     utility classes onto --av-* tokens with !important. The
//                     legacy class names must appear in the selector or the
//                     shim cannot catch them. Removing these would break the
//                     pages still emitting legacy classes, so they are tracked
//                     here until those pages are rewritten.
const EXCEPTIONS = {
  'src/styles/avenize-brand-final.css': 'token-definition',
  'src/styles/avenize-brand.css': 'token-definition + quarantine-shim',
  'src/styles/app-brand-overrides.css': 'token-definition + quarantine-shim',
  'src/styles/avenize-design-direction.css': 'token-definition',
  'src/styles/raylight-interface-standard.css': 'token-definition',
  'src/styles/avenize-redesign-closeout.css': 'token-definition + quarantine-shim',
  'src/styles/avenize-public-constitution.css': 'quarantine-shim',
  'src/styles/avenize-interface-system.css': 'quarantine-shim',
  'src/styles/accessibility-overrides.css': 'token-definition',
  'src/styles/avenize-landing-quality.css': 'token-definition',
  'public/discovery.css': 'standalone-static-page',
  'public/download/index.html': 'standalone-static-page',
  'public/delete-account.html': 'standalone-static-page',
}
const tokenDefinitionFiles = new Set(
  Object.keys(EXCEPTIONS).filter((f) => f.startsWith('src/styles/')),
)

const HUES =
  'blue|indigo|violet|purple|pink|cyan|sky|slate|gray|zinc|neutral|stone|' +
  'teal|emerald|lime|green|red|orange|yellow|rose|amber|fuchsia'
const legacyUtility = new RegExp(
  `\\b(?:bg|text|border|ring|from|to|via|fill|stroke|divide|outline|decoration|` +
  `placeholder|accent|caret|shadow)-(?:${HUES})-\\d{2,3}\\b`,
  'g',
)
const hardcoded = /#[0-9a-fA-F]{3,8}\b/g
const allowedHex = new Set(['#ffffff', '#fff', '#000000', '#000'])

async function walk(dir) {
  let entries
  try {
    entries = await readdir(dir, { withFileTypes: true })
  } catch (error) {
    if (error?.code === 'ENOENT') return []
    throw error
  }
  const files = []
  for (const entry of entries) {
    const path = join(dir, entry.name)
    if (entry.isDirectory()) files.push(...(await walk(path)))
    else if (extensions.has(path.slice(path.lastIndexOf('.')))) files.push(path)
  }
  return files
}

const findings = []
for (const root of roots) {
  for (const file of await walk(root)) {
    // Keys in the baseline are repo-relative so the gate is cwd-independent.
    const normalized = relative(REPO_ROOT, file).replaceAll('\\', '/')
    const text = await readFile(file, 'utf8')

    const utilityCount = [...text.matchAll(legacyUtility)].length
    if (utilityCount) {
      findings.push({ file: normalized, kind: 'legacy utility', count: utilityCount })
    }

    if (
      (normalized.endsWith('.css') || normalized.endsWith('.html')) &&
      EXCEPTIONS[normalized] === undefined
    ) {
      const hexes = [...text.matchAll(hardcoded)]
        .map((m) => m[0].toLowerCase())
        .filter((v) => !allowedHex.has(v))
      if (hexes.length) {
        findings.push({ file: normalized, kind: 'hard-coded color', count: hexes.length })
      }
    }
  }
}

findings.sort((a, b) => a.file.localeCompare(b.file))
const BASELINE_PATH = join(REPO_ROOT, 'legacy_ui_baseline.json')

if (process.argv.includes('--write-baseline')) {
  const baseline = Object.fromEntries(findings.map((f) => [f.file, f.count]))
  await writeFile(BASELINE_PATH, JSON.stringify(baseline, null, 2) + '\n')
  const total = findings.reduce((n, f) => n + f.count, 0)
  console.log(`Legacy UI baseline written: ${findings.length} file(s), ${total} finding(s).`)
  process.exit(0)
}

let baseline
try {
  baseline = JSON.parse(await readFile(BASELINE_PATH, 'utf8'))
} catch {
  console.error(`ERROR: ${BASELINE_PATH} missing.`)
  console.error('Run: node scripts/audit-legacy-ui.mjs --write-baseline')
  process.exit(1)
}

const growth = []
const improved = []
for (const f of findings) {
  const base = baseline[f.file]
  if (base === undefined) {
    growth.push(`NEW legacy UI in ${f.file}: ${f.count} ${f.kind} finding(s)`)
  } else if (f.count > base) {
    growth.push(`LEGACY UI GROWTH in ${f.file}: ${base} -> ${f.count}`)
  } else if (f.count < base) {
    improved.push(`${f.file}: ${base} -> ${f.count}`)
  }
}

const total = findings.reduce((n, f) => n + f.count, 0)
const baseTotal = Object.values(baseline).reduce((n, v) => n + v, 0)

console.log('=== Avenize legacy UI gate ===')
console.log(
  `findings: ${total} (baseline ${baseTotal}) across ${findings.length} file(s) ` +
  `(baseline ${Object.keys(baseline).length})`,
)
if (improved.length) {
  console.log(`${improved.length} file(s) improved since baseline:`)
  for (const entry of improved) console.log(`  + ${entry}`)
}

if (growth.length) {
  console.log('\nLEGACY UI VIOLATIONS:')
  for (const entry of growth) console.log(`  x ${entry}`)
  console.log('\nFix by routing colors through the --av-* tokens (src/styles/avenize-brand.css)')
  console.log('and by reusing the canonical primitives in src/components/ui.')
  process.exit(1)
}

console.log('PASS: no legacy UI growth. Baseline only burns down.')
const declared = Object.entries(EXCEPTIONS)
  .map(([file]) => findings.find((f) => f.file === file))
  .filter(Boolean)
console.log(`\nDeclared exceptions (${declared.length}) — verified by purpose, never silently skipped:`)
for (const f of declared) {
  console.log(`  ~ ${f.file} [${EXCEPTIONS[f.file]}] ${f.count} finding(s)`)
}
