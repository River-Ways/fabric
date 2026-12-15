#!/usr/bin/env node
/**
 * Closure-ledger integrity gate.
 *
 * The ledger has collided twice on CL-IDs: once when three section labels were
 * reused from the closure table, and again when the 2026-10-21 chain-defect
 * sections reused CL-22..CL-27 (already assigned by the certification
 * workstream). Both times two different items shared one ID on `main`, which
 * makes every cross-reference ambiguous and the ledger unusable as an index.
 *
 * A mapping/translation table legitimately names an old label and its new ID,
 * so those regions are excluded. Everything else must satisfy:
 *   1. each closure-table row ID is unique;
 *   2. each ID has at most one DEFINING heading (a heading that starts with the
 *      ID, not a qualified sub-heading such as "negative control", "re-confirmed"
 *      or "Step N").
 *
 * Run: node scripts/check-closure-ledger-ids.mjs
 */
import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const LEDGER = 'docs/operations/CLOSURE_LEDGER_2026-10-16.md'
const path = join(process.cwd(), LEDGER)

if (!existsSync(path)) {
  console.error(`closure-ledger: ${LEDGER} not found`)
  process.exit(1)
}
const lines = readFileSync(path, 'utf8').split('\n')
const problems = []

// --- regions that translate an old label to a new ID, by design -------------
const skip = new Set()
const inRange = (from, stopRe) => {
  let j = from
  while (j < lines.length && !stopRe.test(lines[j])) {
    skip.add(j)
    j++
  }
}
lines.forEach((l, i) => {
  if (/^## ID mapping/.test(l)) inRange(i, /^## Closure table/)
  if (/^#{3} Second collision/.test(l)) inRange(i, /^## /)
})

// --- 1. unique closure-table row IDs ---------------------------------------
const rowIds = []
lines.forEach((l, i) => {
  if (skip.has(i)) return
  const m = /^\|\s*(CL-\d+[a-z]?)\s*\|/.exec(l)
  if (!m) return
  // Closure table: | ID | Severity | Item | State | Evidence |
  // The item is cell 3; fall back to cell 2 for a differently shaped row.
  const cells = l.split('|').map(c => c.trim())
  const item = cells[3] && cells[3].length > 3 ? cells[3] : cells[2] || ''
  rowIds.push({ id: m[1], line: i + 1, item })
})
const seen = new Map()
for (const { id, line } of rowIds) {
  if (seen.has(id)) {
    problems.push(`duplicate closure-table row ${id} (lines ${seen.get(id)} and ${line})`)
  } else {
    seen.set(id, line)
  }
}

// --- 2. at most one defining heading per ID --------------------------------
// A heading may name several IDs ("## CL-19 + CL-20 - ..."), so parse the run of
// IDs at the start. QUALIFIED sub-headings (negative control / re-confirmed /
// Step N) annotate an existing item rather than defining a new one.
const QUALIFIED = /^\s*(\(\s*P\d\s*\))?\s*(negative control|re-confirmed|steps?\b|step \d)/i
const headingBody = i => {
  let j = i + 1
  const out = []
  while (j < lines.length && !/^#{2,3} /.test(lines[j])) out.push(lines[j++])
  return out.join(' ')
}
const defs = new Map()
lines.forEach((l, i) => {
  const m = /^#{2,3} (CL-\d+[a-z]?(?:\s*\+\s*CL-\d+[a-z]?)*)(.*)/.exec(l)
  if (!m) return
  const ids = m[1].split(/\s*\+\s*/)
  const rest = m[2]
  if (QUALIFIED.test(rest)) return
  const body = headingBody(i)
  for (const id of ids) {
    if (!defs.has(id)) defs.set(id, [])
    defs.get(id).push({ line: i + 1, rest: rest.trim(), body })
  }
})
for (const [id, list] of defs) {
  if (list.length > 1) {
    problems.push(
      `ID ${id} has ${list.length} defining headings: ` +
        list.map(d => `line ${d.line} "${d.rest.slice(0, 60)}"`).join('; '),
    )
  }
}

// --- 3. a section must describe the same item as its table row -------------
// This is the check that catches the real collision. Two items can each be
// unique within their own region (row IDs unique, heading IDs unique) yet still
// share an ID across regions -- that is exactly how CL-22..CL-27 collided. The
// only mechanical signal is that the two texts describe different things, so
// compare their significant vocabulary. An index row and its detail section
// paraphrase the same item; a collision does not.
const STOP = new Set([
  'the','a','an','and','or','of','to','in','is','are','was','were','for','on',
  'with','at','by','from','that','this','it','its','be','been','has','have',
  'had','not','no','but','as','into','than','then','so','if','when','which',
  'cl','id','p1','p2','p3','p0','after','before','instead','leaving','only',
])
const words = s =>
  new Set(
    s.toLowerCase()
      .replace(/`[^`]*`/g, ' ')
      // split hyphens too, so "scheduled-quota" yields {scheduled, quota} and
      // can match a section that says "quota" plainly
      .replace(/[^a-z0-9\s]/g, ' ')
      .split(/\s+/)
      .filter(w => w.length > 2 && !STOP.has(w)),
  )
const rowBy = new Map(rowIds.map(r => [r.id, r]))
for (const [id, list] of defs) {
  const row = rowBy.get(id)
  if (!row) continue
  const a = words(row.item)
  const b = words(list[0].rest + ' ' + list[0].body)
  if (!a.size || !b.size) continue
  const shared = [...a].filter(w => b.has(w)).length
  const overlap = shared / Math.min(a.size, b.size)
  if (overlap < 0.25) {
    problems.push(
      `ID ${id} is used by two different items: table row (line ${row.line}) ` +
        `"${row.item.slice(0, 55)}" vs section (line ${list[0].line}) ` +
        `"${list[0].rest.slice(0, 55)}" -- vocabulary overlap ${overlap.toFixed(2)}`,
    )
  }
}

// --- 4. the closure table is the index: every section ID must have a row ----
// This is what caught CL-14 duplicating CL-04: an ID that has a detail section
// but no closure-table row is either an un-indexed item or a second label for
// an item already listed. Both are integrity defects -- the table is canonical,
// so a section that is not in it cannot be found by reading the table.
for (const id of defs.keys()) {
  if (!rowBy.has(id)) {
    problems.push(
      `ID ${id} has a defining heading (line ${defs.get(id)[0].line}) but no ` +
        `closure-table row -- the table is the index, so either add the row or ` +
        `fold the section into the existing item it duplicates`,
    )
  }
}

// --- report ----------------------------------------------------------------
if (problems.length) {
  console.error('closure-ledger ID integrity: FAIL')
  for (const p of problems) console.error(`  - ${p}`)
  console.error(
    '\nResolve by renumbering the LATER item to a fresh ID and recording the ' +
      'translation in the ledger\'s mapping table. The closure table is canonical.',
  )
  process.exit(1)
}
console.log(
  `closure-ledger ID integrity: PASS (${rowIds.length} unique rows, ` +
    `${defs.size} IDs, one defining heading each)`,
)
