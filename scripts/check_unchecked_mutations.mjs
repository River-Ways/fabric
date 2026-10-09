#!/usr/bin/env node
/**
 * Gate: a supabase write whose result is discarded entirely.
 *
 * Two builders RESOLVE with { data, error } instead of throwing on a failure:
 *
 *   - the table builder — `await supabase.from(t).insert(row)`
 *   - storage-js       — `await supabase.storage.from(b).remove([p])`, which
 *     returns { data: null, error } for any StorageError and rethrows only a
 *     non-StorageError. A `.catch()` therefore cannot observe a denied bucket
 *     policy or a missing object; the failure is silent.
 *
 * Discarding either result makes a failed write indistinguishable from a
 * successful one: the UI proceeds as though it worked and nothing reports
 * otherwise.
 *
 *   await supabase.from('t').insert(row)                     // FLAGGED
 *   const { error } = await supabase.from('t').insert(row)   // fine (inspected)
 *   return supabase.from('t').insert(row)                    // fine (forwarded)
 *   supabase.from('t').insert(row).then(handle)              // fine (handled)
 *   storage.from(b).remove([p]).catch(() => undefined)       // FLAGGED (swallows)
 *   storage.from(b).remove([p]).catch(e => { throw e })      // fine (reports)
 *
 * `supabase.auth.*` and `functions.invoke()` genuinely reject, so wrapping
 * those in try/catch is correct and they are not checked.
 *
 * Parsed, not pattern-matched. A regex cannot distinguish
 * `const { error } = cond ? await a() : await b()` (captured) from a bare
 * `await a()` on the next line (discarded), and it mis-handles nested braces —
 * both produced wrong verdicts when this gate was regex-based.
 *
 * The analysis walks OUTWARD from the write to the outermost link of the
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
  // Fire-and-forget telemetry and background jobs. These write a record the
  // user never asked for and cannot act on, so surfacing a failure would be
  // noise. Each one must still be a WRITE THAT CANNOT LOSE USER DATA — an
  // event row, a counter, or a rate-limit reset. Anything a user pressed that
  // persists business state must report its own failure instead.
  'src/lib/analytics.tsx':
    'Usage telemetry. The event is informational; the caller is a route/view observer with no user-visible outcome.',
  'src/lib/auditLogger.ts':
    'Audit-trail and search-counter writes. The audited action has already committed; failing the user here would misreport a success as an error.',
  'src/lib/authSecurity.ts':
    'Rate-limit reset after a successful sign-in. Best-effort by design: a failure must never block or fail a valid login.',
  'src/lib/eventTracker.ts':
    'Engagement/learning telemetry. Feeds analytics only; no user-facing consequence and no business record.',
  'src/lib/businessOS.ts':
    'Background intelligence refresh (run_recommendation_rules, compute_business_health) and a capture view counter. Server-side cron owns these; the inline call is an opportunistic nudge.',
}

const MUTATIONS = new Set(['insert', 'update', 'upsert', 'delete'])
// storage-js resolves with { data, error } for any StorageError (it rethrows
// only non-StorageError), so `.catch()` cannot observe the failures that
// actually happen — a denied bucket policy or a missing object is silent.
const STORAGE_MUTATIONS = new Set(['remove', 'upload', 'move', 'copy', 'update'])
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

/** `supabase.rpc(...)` — an RPC can write, and supabase-js resolves with
 * { data, error } rather than throwing, so a discarded result hides the error. */
function isRpcCall(node) {
  return (
    node?.type === 'CallExpression' &&
    isMember(node.callee) &&
    node.callee.property?.name === 'rpc' &&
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

/** `supabase.storage.from(bucket).<mutation>(...)` */
function isStorageMutation(node) {
  if (node?.type !== 'CallExpression' || !isMember(node.callee)) return false
  if (!STORAGE_MUTATIONS.has(node.callee.property?.name)) return false
  const inner = node.callee.object
  return (
    inner?.type === 'CallExpression' &&
    isMember(inner.callee) &&
    inner.callee.property?.name === 'from' &&
    inner.callee.object?.type === 'MemberExpression' &&
    inner.callee.object.property?.name === 'storage' &&
    inner.callee.object.object?.type === 'Identifier' &&
    inner.callee.object.object.name === 'supabase'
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
    const isTable = isTableMutation(node)
    const isStorage = isStorageMutation(node)
    const isRpc = isRpcCall(node)
    if (!isTable && !isStorage && !isRpc) continue
    if (isUsed(node, parents, isStorage)) continue
    findings.push(node)
  }
  return findings
}

/** True when a `.catch(handler)` handler swallows rather than reporting. */
function handlerSwallows(handler) {
  if (!handler) return true
  // `() => undefined`, `.catch(() => {})`, `.catch(() => null)`
  const body = handler.body
  if (!body) return true
  if (body.type !== 'BlockStatement') return body.type !== 'ThrowStatement'
  // A block that never throws cannot surface the error it claims to handle.
  const hasThrow = JSON.stringify(body).includes('"ThrowStatement"')
  return !hasThrow
}

/** Walk outward through the fluent chain, awaits, parens, ternaries. */
function isUsed(node, parents, isStorage) {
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
      if (isMember(cur) && CONSUMERS.has(cur.property?.name)) {
        // For storage, `.catch()` is not a real handler: storage-js RESOLVES
        // with { data, error } for a StorageError and only rethrows
        // non-StorageError, so the callback cannot observe a denied policy or
        // a missing object. A swallowing catch therefore hides the failure.
        if (isStorage && cur.property.name === 'catch') {
          return !handlerSwallows(p.arguments?.[0])
        }
        return true
      }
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
    console.error('FAIL: supabase write whose result is discarded entirely:')
    for (const f of findings) console.error(`  ${f.path}:${f.line}: .${f.kind}()`)
    console.error(
      '\nA supabase table builder and storage-js both RESOLVE with { data, error } and do not ' +
        'throw, so discarding the result (or wrapping it in a swallowing .catch()) means a ' +
        'failed write is indistinguishable from a successful one. Destructure `error` and ' +
        'report it. If the failure genuinely must not interrupt the user, add the file to ' +
        'EXCEPTIONS with the reason.',
    )
    return 1
  }

  console.log(
    `OK: no discarded supabase mutation (${Object.keys(EXCEPTIONS).length} reviewed exception(s))`,
  )
  return 0
}

process.exit(main())
