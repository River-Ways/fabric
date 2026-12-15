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

const ROOT = process.argv.includes("--components") ? "src/components" : "src/pages"

// Action handlers a user triggers directly.
const ACTION =
  /^(handle|on[A-Z]|submit|save|create|update|delete|remove|add|edit|approve|reject|send|invite|upload|assign|complete|publish|toggle|confirm|cancel|archive|start|stop|mark|record|apply|import|export|generate|run|reset|link|unlink|share|move|set[A-Z])/

// Sites that must stay silent, with the reason.
//
// Keyed by `<path>:<handler>`, NOT `<path>:<line>`. A line number goes stale the
// moment anyone edits above the site, which silently un-excepts it: the gate
// then reports a reviewed decision as a fresh failure, or (worse) a real
// regression inherits a stale exception and is never reported. Handler names
// survive refactors far better and are what the reviewer actually reasoned about.
const EXCEPTIONS = {
  // Cancelling the browser's screen-share picker rejects getDisplayMedia. That
  // is a user decision, not a failure, and an error message would be wrong.
  'src/pages/MeetingCapture.tsx:toggleScreen':
    'getDisplayMedia rejects when the user cancels the picker — not a failure',
  // Internal WebAudio wiring for the recording mix. A missing track here is
  // handled by the recorder continuing without that source.
  'src/pages/MeetingCapture.tsx:addRecordAudioStream':
    'optional audio-graph wiring; recording continues without the source',
  // Post-meeting transcription is a background follow-up after the recording is
  // already saved and confirmed to the user.
  'src/pages/MeetingCapture.tsx:startRecording':
    'background transcription after the recording is already saved',
  // The selection upsert is advisory: the business is already created by this
  // point, so a failed curation write must not block onboarding completion.
  'src/pages/Onboarding.tsx:completeSetup':
    'workspace selection is advisory; onboarding completion must not block',
  // The audit already falls back to a client-side scan when the RPC or the
  // findings table is unavailable; the outcome is reported to the user below.
  'src/pages/SelfAudit.tsx:runAudit':
    'falls back to a client-side audit; the outcome is reported to the user',
  // Clearing the pre-signup context is housekeeping after the account already
  // exists; a failure here cannot affect the signup outcome.
  'src/pages/Signup.tsx:handleSubmit':
    'localStorage housekeeping after a successful signup — best effort',
  // Display preference, not business data: the metric simply renders in its
  // default representation on a browser that refuses storage.
  'src/components/RepresentationEngine.tsx:savePref':
    'a display preference for one browser; the default representation is used instead',
  // Counting a view is telemetry, and the user's actual action — reading the
  // announcement — succeeded. An error message would tell them a read failed
  // when it did not. The read state advances locally so the unread ring clears
  // regardless of the counter. Locked by announcementViewTelemetry.test.ts.
  'src/pages/Announcements.tsx:handleMarkViewed':
    'view counting is telemetry; the read itself succeeded and an error would misreport it',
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

// A mutation's error is often inspected with `if (error) { … }` rather than a
// catch. The same rule applies: inspecting an error and only logging it leaves
// the user with an unchanged screen.
const ERROR_BRANCH =
  /if\s*\(\s*(?:[a-zA-Z_$][\w$]*)?[Ee]rror\s*\)\s*\{([^{}]*(?:\{[^{}]*\}[^{}]*)*)\}/g

for (const file of walk(ROOT)) {
  const rel = relative(process.cwd(), file)
  const src = readFileSync(file, 'utf8')
  const { program } = parseSync(file, src)
  const parents = new Map()

  const nodes = [
    ...collect(program, 'CatchClause', parents),
    ...collect(program, 'FunctionDeclaration', parents),
    ...collect(program, 'VariableDeclarator', parents).filter(
      (v) => v.init?.type === 'ArrowFunctionExpression' || v.init?.type === 'FunctionExpression',
    ),
  ]

  for (const node of nodes) {
    if (node.type === 'CatchClause') {
      if (reports(node.body)) continue
      const name = ownerName(node, parents)
      if (!ACTION.test(name)) continue
      const line = src.slice(0, node.start).split('\n').length
      if (EXCEPTIONS[`${rel}:${name}`]) continue
      findings.push({ path: rel, line, name, kind: 'catch' })
      continue
    }
    // Function-level scan for `if (error) { … }` branches that only log.
    const name = node.id?.name || ownerName(node, parents)
    if (!ACTION.test(name)) continue
    const body = src.slice(node.start, node.end)
    ERROR_BRANCH.lastIndex = 0
    let m
    while ((m = ERROR_BRANCH.exec(body))) {
      const inner = m[1]
      if (!/console\.(error|warn)/.test(inner)) continue
      if (/(toast|Toast|alert|setError|set[A-Z]|throw|reject|dispatch)/.test(inner)) continue
      const line = src.slice(0, node.start + m.index).split('\n').length
      if (EXCEPTIONS[`${rel}:${name}`]) continue
      findings.push({ path: rel, line, name, kind: 'error-branch' })
    }
  }
}

if (list) for (const f of findings) console.log(`${f.path}:${f.line}  ${f.name}  [${f.kind}]`)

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
