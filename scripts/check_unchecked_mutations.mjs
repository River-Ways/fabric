#!/usr/bin/env node
/**
 * Gate: a supabase table mutation whose result is discarded entirely.
 *
 * `await supabase.from(t).insert(row)` RESOLVES with { data, error } — it does
 * not throw on a database error. Discarding the result therefore makes a failed
 * write indistinguishable from a successful one: the UI proceeds as though it
 * worked and nothing anywhere reports otherwise.
 *
 *   await supabase.from('t').insert(row)                     // FLAGGED
 *   const { error } = await supabase.from('t').insert(row)   // fine (inspected)
 *   return supabase.from('t').insert(row)                    // fine (forwarded)
 *   supabase.from('t').insert(row).then(...)                 // fine (handled)
 *
 * Only the *table builder* is checked. `supabase.auth.*`, `storage.*` and
 * `functions.invoke()` genuinely reject, so wrapping those is correct.
 *
 * Parsed, not pattern-matched. A regex cannot distinguish
 * `const { error } = cond ? await a() : await b()` (captured) from a bare
 * `await a()` on the next line (discarded), and it mis-handles nested braces —
 * both produced wrong verdicts when this gate was regex-based.
 *
 * The analysis walks OUTWARD from the mutation to the outermost link of the
 * fluent chain, then asks how that value is used. Walking outward matters:
 * `...update(x).eq(...)` discards the result even though an inner `.update()`
 * looks like a statement of its own.
 *
 * Usage:
 *   node scripts/check_unchecked_mutations.mjs
 *   node scripts/check_unchecked_mutations.mjs --list
 */
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join, relative } from 'node:path'
import { parseSync } from 'oxc-parser'

const ROOT = new URL('..', import.meta.url).pathname.replace(/\/$/, '')
const SRC = join(ROOT, 'src')
const SKIP_DIRS = new Set(['node_modules', '__tests__'])

// Reviewed exceptions: a mutation whose failure genuinely must not interrupt the
// user, reported elsewhere or not load-bearing. path -> reason.
const EXCEPTIONS = {
  'src/lib/GamificationContext.tsx':
    'Gamification is optional: the loader falls back to zero XP, and a missing table must never block the app.',
  'src/pages/CommentsAndTimeline.tsx':
    'The timeline entry accompanies an already-persisted comment; the comment write and each attachment are handled individually.',
}

const MUTATIONS = new Set(['insert', 'update', 'upsert', 'delete'])
const CONSUMERS = new Set(['then', 'catch', 'finally', 'throwOnError', 'single', 'maybeSingle'])

function walk(dir) {
  const out = []
  for (const name of readdirSync(dir)) {
    if (SKIP_DIRS.has(name)) continue
    const full = join(dir, name)
    if (statSync(full).isDirectory()) out.push(...walk(full))
    else if (/\.tsx?$/.test(name)) out.push(full)
  }
  return out
}

const isMember = (n) => n && n.type === 'MemberExpression'

/** `supabase.from(...)` */
function isSupabaseFrom(node) {
  return (
    node?.type === 'CallExpression' &&
    isMember(node.callee) &&
    node.callee.property?.name === 'from' &&
    node.callee.object?.type === 'Identifier' &&
    node.callee.object.name === 'supabase'
  )
}

/** `supabase.from(...).<mutation>(...)` */
function isTableMutation(node) {
  return (
    node?.type === 'CallExpression' &&
    isMember(node.callee) &&
    MUTATIONS.has(node.callee.property?.name) &&
    isSupabaseFrom(node.callee.object)
  )
}

function findDiscards(program) {
  const findings = []
  // parent map so we can walk outward without threading it through recursion
  const parents = new Map()
  const record = (node, parent) => {
    parents.set(node, parent)
    for (const key of Object.keys(node)) {
      if (key === 'type' || key === 'start' || key === 'end') continue
      const v = node[key]
      if (Array.isArray(v)) {
        for (const item of v) if (item && typeof item.type === 'string') record(item, node)
      } else if (v && typeof v.type === 'string') {
        record(v, node)
      }
    }
  }
  for (const stmt of program.body) record(stmt, null)

  for (const [node] of parents) {
    if (!isTableMutation(node)) continue
    if (isUsed(node, parents)) continue
    findings.push(node)
  }
  return findings
}

/** Walk outward through the fluent chain, awaits, parens, ternaries. */
function isUsed(node, parents) {
  let cur = node
  for (;;) {
    const p = parents.get(cur)
    if (!p) return false

    if (isMember(p) && p.object === cur) {
      // Part of a longer chain (.eq, .select, ...): keep walking outward.
      cur = p
      continue
    }
    if (p.type === 'CallExpression' && p.callee === cur) {
      // `.select()` / `.single()` / `.then()` consume the value outright.
      if (isMember(cur) && CONSUMERS.has(cur.property?.name)) return true
      cur = p
      continue
    }
    if (p.type === 'AwaitExpression' && p.argument === cur) {
      cur = p
      continue
    }
    if (p.type === 'ParenthesizedExpression' && p.expression === cur) {
      cur = p
      continue
    }
    if (p.type === 'ConditionalExpression') {
      // The branch's value is used iff the conditional itself is.
      cur = p
      continue
    }
    if (p.type === 'ExpressionStatement' && p.expression === cur) {
      return false // discarded
    }
    // Variable initialiser, return, argument, property value, JSX, ...: used.
    return true
  }
}

function main() {
  const list = process.argv.includes('--list')
  const findings = []

  for (const file of walk(SRC)) {
    const rel = relative(ROOT, file)
    if (rel in EXCEPTIONS) continue
    const text = readFileSync(file, 'utf8')
    const { program, errors } = parseSync(file, text)
    if (errors?.length) {
      console.error(`FAIL: could not parse ${rel}: ${errors[0].message}`)
      return 1
    }
    for (const node of findDiscards(program)) {
      findings.push({
        path: rel,
        line: text.slice(0, node.start).split('\n').length,
        kind: node.callee.property.name,
      })
    }
  }

  if (list) for (const f of findings) console.log(`${f.path}:${f.line}: .${f.kind}()`)

  if (findings.length) {
    console.error('FAIL: supabase mutation whose result is discarded entirely:')
    for (const f of findings) console.error(`  ${f.path}:${f.line}: .${f.kind}()`)
    console.error(
      '\nA supabase table builder resolves with { data, error } and does not throw, so ' +
        'discarding the result means a failed write is indistinguishable from a successful ' +
        'one. Destructure `error` and report it. If the failure genuinely must not interrupt ' +
        'the user, add the file to EXCEPTIONS with the reason.',
    )
    return 1
  }

  console.log(
    `OK: no discarded supabase mutation (${Object.keys(EXCEPTIONS).length} reviewed exception(s))`,
  )
  return 0
}

process.exit(main())
