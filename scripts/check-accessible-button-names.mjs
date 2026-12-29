#!/usr/bin/env node
/**
 * check-accessible-button-names.mjs
 *
 * Fails on a <button> that has NO accessible name. A screen reader announces
 * such a control as just "button" (WCAG 2.2 AA 4.1.2 Name, Role, Value).
 *
 * An accessible name can be supplied by ANY of these, and only a button with
 * NONE of them is a violation — this is deliberately stricter than "lacks a
 * literal aria-label", because the owner's instruction was to not blind-add
 * labels to buttons that already have valid names:
 *   - aria-label="..."
 *   - aria-labelledby="..."
 *   - title="..."
 *   - literal text children
 *   - a dynamic child ({label}, {t('x')}, {someVar}) — assumed to render text
 *   - an sr-only / visually-hidden span containing text
 *
 * A button whose children are ONLY icon elements (an <XIcon/> component or an
 * <svg>) with no text is the violation class.
 *
 * Ratchet: pre-existing violations are recorded in a baseline file so the gate
 * blocks GROWTH while the debt burns down (same pattern as
 * check_design_constitution.py).
 *
 * Usage:
 *   node scripts/check-accessible-button-names.mjs            # check
 *   node scripts/check-accessible-button-names.mjs --baseline # refresh baseline
 */
import { readFileSync, writeFileSync, readdirSync, statSync, existsSync } from 'node:fs'
import { join, relative, resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const BASELINE = join(root, 'scripts', 'accessible_button_baseline.json')

function walk(dir, out = []) {
  for (const entry of readdirSync(dir)) {
    const p = join(dir, entry)
    const st = statSync(p)
    if (st.isDirectory()) walk(p, out)
    else if (/\.tsx$/.test(entry)) out.push(p)
  }
  return out
}

// Strip // and /* */ comments so a commented-out button is not counted.
function stripComments(s) {
  return s
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/(^|[^:])\/\/[^\n]*/g, '$1')
}

// Return the inner text of the <button ...> element starting at `start`,
// or null if it is self-closing. Also returns the opening tag text, found with
// the SAME brace-aware scan so an arrow `=>` inside an attribute does not
// truncate it early (a naive indexOf('>') stops at the first `=>`).
function buttonParts(src, start) {
  let i = start + '<button'.length
  let depth = 0
  for (; i < src.length; i++) {
    const c = src[i]
    if (c === '{') depth++
    else if (c === '}') depth--
    else if (c === '>' && depth === 0) break
  }
  const openTag = src.slice(start, i + 1)
  if (src[i - 1] === '/') return { openTag, inner: null } // self-closing
  const openEnd = i + 1
  let depthBtn = 0
  for (let j = openEnd; j < src.length; j++) {
    if (src.startsWith('<button', j)) depthBtn++
    else if (src.startsWith('</button>', j)) {
      if (depthBtn === 0) return { openTag, inner: src.slice(openEnd, j) }
      depthBtn--
    }
  }
  return { openTag, inner: null }
}

function hasTextChild(inner) {
  if (inner == null) return true // unparsed — do not flag
  // literal text (letters) outside JSX expressions
  const withoutExpr = inner.replace(/\{[\s\S]*?\}/g, '')
  if (/[A-Za-z]/.test(withoutExpr.replace(/<[^>]*>/g, ''))) return true
  // a dynamic expression child — assumed to render a label
  if (/\{[^}]+\}/.test(inner)) return true
  // an sr-only / visually-hidden span with text
  if (/(sr-only|visually-hidden)/.test(inner) && /[A-Za-z]/.test(inner)) return true
  return false
}

function findViolations(file, src) {
  const clean = stripComments(src)
  const out = []
  const re = /<button\b/g
  let m
  while ((m = re.exec(clean))) {
    const start = m.index
    const { openTag, inner } = buttonParts(clean, start)
    if (inner == null) continue
    if (/aria-label=|aria-labelledby=|title=/.test(openTag)) continue
    if (hasTextChild(inner)) continue
    const line = clean.slice(0, start).split('\n').length
    out.push({
      file: relative(root, file),
      line,
      openTag: openTag.replace(/\s+/g, ' ').slice(0, 110),
      inner: (inner || '').replace(/\s+/g, ' ').trim().slice(0, 90),
    })
  }
  return out
}

const files = walk(join(root, 'src'))
const violations = []
for (const f of files) {
  violations.push(...findViolations(f, readFileSync(f, 'utf8')))
}

if (process.argv.includes('--baseline')) {
  const counts = {}
  for (const v of violations) counts[v.file] = (counts[v.file] || 0) + 1
  writeFileSync(BASELINE, JSON.stringify({ total: violations.length, by_file: counts }, null, 2) + '\n')
  console.log(`baseline written: ${violations.length} violations across ${Object.keys(counts).length} files`)
  process.exit(0)
}

if (process.argv.includes('--list')) {
  for (const v of violations) {
    console.log(`${v.file}:${v.line}  ${v.openTag}`)
    console.log(`   inner: ${v.inner}`)
  }
  console.log(`\ntotal: ${violations.length}`)
  process.exit(violations.length ? 1 : 0)
}

if (violations.length === 0) {
  console.log('PASS: no button lacks an accessible name')
  process.exit(0)
}

// Group and compare against baseline (block growth, allow burn-down).
const counts = {}
for (const v of violations) counts[v.file] = (counts[v.file] || 0) + 1
let baseline = { total: 0, by_file: {} }
if (existsSync(BASELINE)) baseline = JSON.parse(readFileSync(BASELINE, 'utf8'))

console.log(`buttons without an accessible name: ${violations.length}`)
for (const [file, n] of Object.entries(counts).sort()) {
  const was = baseline.by_file?.[file] || 0
  const flag = n > was ? ' [GROWTH]' : ''
  console.log(`  ${String(n).padStart(3)}  ${file}${flag}`)
}

const growthFiles = new Set(
  Object.entries(counts)
    .filter(([file, count]) => count > (baseline.by_file?.[file] || 0))
    .map(([file]) => file),
)
const grew = growthFiles.size > 0
if (grew) {
  console.error('\nNew icon-only button findings (file:line, opening tag, child content):')
  for (const violation of violations) {
    if (growthFiles.has(violation.file)) {
      console.error(`  ${violation.file}:${violation.line} ${violation.openTag} | children: ${violation.inner}`)
    }
  }
  console.error('\nFAIL: accessible-name debt GREW. Add aria-label/aria-labelledby to new icon-only buttons.')
  process.exit(1)
}
console.log(`\nOK: within baseline (${baseline.total}). Burn it down; do not let it grow.`)
