#!/usr/bin/env node
/**
 * Gate: an action handler that fails silently.
 *
 * §23 requires that a failure tell the user what happened and what they can do
 * next. When a user presses something and the handler swallows the failure —
 * no message, no state change, no rethrow — the screen simply does not change
 * and the user cannot tell a failed action from one that was never attempted.
 *
 * Scope is deliberately narrow, because a gate nobody reads is not a gate.
 * Only ACTION handlers are checked: functions named `handle*`, `on*`,
 * `submit`, `save`, `approve`, `upload`, `run*`, … — the ones a user triggers.
 * A LOADER (`load*`, `fetch*`, `refresh*`) legitimately swallows a failure and
 * shows an empty state, and a lib helper is called from many places so
 * reporting there would duplicate every message. Both are out of scope.
 *
 * A catch counts as reporting if it:
 *   - calls a message/state setter (toast, alert, setError, any `set[A-Z]`)
 *   - assigns to a variable (which the caller may surface)
 *   - rethrows
 *
 * `console.*` does NOT count. Console output goes to devtools, not to the user,
 * so a catch whose only effect is a log is exactly the defect this checks.
 *
 * Usage:
 *   node scripts/check_silent_catch.mjs
 *   node scripts/check_silent_catch.mjs --list
 */
import { readFileSync, readdirSync } from 'node:fs'
import { join, relative } from 'node:path'
import { parseSync } from 'oxc-parser'

const ROOT = 'src/pages'

// Action handlers a user triggers directly.
const ACTION =
  /^(handle|on[A-Z]|submit|save|create|update|delete|remove|add|edit|approve|reject|send|invite|upload|assign|complete|publish|toggle|confirm|cancel|archive|start|stop|mark|record|apply|import|export|generate|run|reset|link|unlink|share|move|set[A-Z])/

// Sites that must stay silent, with the reason. Keyed by `<file>:<line>`.
const EXCEPTIONS = {
  // Cancelling the browser's screen-share picker rejects getDisplayMedia. That
  // is a user decision, not a failure, and an error message would be wrong.
  'src/pages/MeetingCapture.tsx:130':
    'getDisplayMedia rejects when the user cancels the picker — not a failure',
  // Internal WebAudio wiring for the recording mix. A missing track here is
  // handled by the recorder continuing without that source.
  'src/pages/MeetingCapture.tsx:151':
    'optional audio-graph wiring; recording continues without the source',
  // Post-meeting transcription is a background follow-up after the recording is
  // already saved and confirmed to the user.
  'src/pages/MeetingCapture.tsx:191':
    'background transcription after the recording is already saved',
  // Reading the pre-signup context is a best-effort fallback; a miss returns ''.
  'src/pages/Onboarding.tsx:174':
    'pre-signup context read; a miss falls back to an empty value',
  // Selection is advisory — a failure must not block onboarding completion.
  'src/pages/Onboarding.tsx:314':
    'workspace selection is advisory; onboarding completion must not block',
  'src/pages/Onboarding.tsx:355':
    'localStorage cleanup after a successful signup — best effort',
  'src/pages/Signup.tsx:109':
    'localStorage cleanup after a successful signup — best effort',
  // The audit already falls back to a client-side scan when the RPC or the
  // findings table is unavailable; the outcome is reported to the user below.
  'src/pages/SelfAudit.tsx:70':
    'falls back to a client-side audit; the outcome is reported to the user',
}

const MESSAGE_CALLS = [
  /^toast$/i, /^showToast$/i, /^addToast$/i, /^setToast$/i, /^alert$/i,
  /^notify$/i, /^onToast$/i, /^reportError$/i, /^handleError$/i, /^fail$/i,
]

function walk(dir) {
  return readdirSync(dir)
    .filter((n) => n.endsWith('.tsx') || n.endsWith('.ts'))
    .map((n) => join(dir, n))
}

function collect(node, type, parents, parent = null, acc = []) {
  if (!node || typeof node !== 'object') return acc
  if (Array.isArray(node)) {
    for (const n of node) collect(n, type, parents, parent, acc)
    return acc
  }
  if (parent) parents.set(node, parent)
  if (node.type === type) acc.push(node)
  for (const key of Object.keys(node)) {
    if (key === 'type') continue
    collect(node[key], type, parents, node, acc)
  }
  return acc
}

function reports(node) {
  if (!node || typeof node !== 'object') return false
  if (Array.isArray(node)) return node.some(reports)
  if (node.type === 'ThrowStatement' || node.type === 'AssignmentExpression') return true
  if (node.type === 'CallExpression') {
    const c = node.callee
    if (c?.type === 'Identifier' && MESSAGE_CALLS.some((re) => re.test(c.name))) return true
    if (c?.type === 'Identifier' && /^set[A-Z]/.test(c.name)) return true
  }
  for (const key of Object.keys(node)) {
    if (key === 'type') continue
    if (reports(node[key])) return true
  }
  return false
}

/** Nearest enclosing named function, so we can tell an action from a loader. */
function ownerName(node, parents) {
  let cur = node
  while ((cur = parents.get(cur))) {
    if (cur.type === 'FunctionDeclaration' && cur.id) return cur.id.name
    if (cur.type === 'VariableDeclarator' && cur.id?.name) return cur.id.name
    if (cur.type === 'Property' && cur.key?.name) return cur.key.name
    if (cur.type === 'MethodDefinition' && cur.key?.name) return cur.key.name
    if (cur.type === 'ObjectProperty' && cur.key?.name) return cur.key.name
  }
  return ''
}

const list = process.argv.includes('--list')
const findings = []

for (const file of walk(ROOT)) {
  const rel = relative(process.cwd(), file)
  const src = readFileSync(file, 'utf8')
  const { program } = parseSync(file, src)
  const parents = new Map()

  for (const cat of collect(program, 'CatchClause', parents)) {
    if (reports(cat.body)) continue
    const name = ownerName(cat, parents)
    if (!ACTION.test(name)) continue
    const line = src.slice(0, cat.start).split('\n').length
    if (EXCEPTIONS[`${rel}:${line}`]) continue
    findings.push({ path: rel, line, name })
  }
}

if (list) for (const f of findings) console.log(`${f.path}:${f.line}  ${f.name}`)

if (findings.length) {
  console.error('FAIL: action handler that fails silently:')
  for (const f of findings) console.error(`  ${f.path}:${f.line}  ${f.name}`)
  console.error(
    '\n§23 requires a failure to tell the user what happened and what they can do next. ' +
      'This handler has no message, no state change and no rethrow, so the screen does not ' +
      'change and the user cannot tell a failed action from one that was never attempted. ' +
      'Surface a message (toast/alert/error state) or rethrow, or add the site to ' +
      'EXCEPTIONS with the reason it must stay silent.',
  )
  process.exit(1)
}

console.log(
  `OK: no silent action handler in ${ROOT} (${Object.keys(EXCEPTIONS).length} reviewed exception(s))`,
)
