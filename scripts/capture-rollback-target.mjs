#!/usr/bin/env node
// Capture the rollback target before a production promotion.
//
// WHY THIS EXISTS
// `wrangler rollback [version-id]` needs a version id to roll back TO. The
// production workflow deployed without ever recording one, so in an incident
// "roll back" had no target — the operator would have to find the previous
// version by hand while production was broken. This script captures it before
// the new version is published, which is the only moment the previous version
// is still the current one.
//
// WHAT IT DOES NOT DO
// It does not deploy, roll back, or write to Cloudflare. It reads the current
// production state and appends a durable record. Reads only.
//
// FAILURE POLICY: NON-BLOCKING, DELIBERATELY
// A missing rollback target degrades recovery; it does not justify blocking a
// deploy that is otherwise ready. So this never fails the promotion. It exits 0
// and records the reason. The runbook treats an absent record as a known
// degraded state, not as a silent success.
//
// The record is a release fact, not a secret: version ids and commit SHAs only.

import { execFileSync } from 'node:child_process'
import { appendFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const RECORD = resolve(ROOT, 'docs/operations/RELEASE_ROLLBACK_TARGETS.json')
const WRANGLER = 'wrangler@4.133.0'

function run(args) {
  // --json keeps this machine-readable. The CLI is pinned to the same version
  // the deploy uses, so a CLI change cannot make the record silently wrong.
  return execFileSync('npx', ['--yes', WRANGLER, ...args], {
    cwd: ROOT,
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
    timeout: 120_000,
  })
}

function parseJson(raw) {
  const text = String(raw).trim()
  if (!text) return null
  // Wrangler prints banners/log lines around JSON in some versions; take the
  // outermost JSON document rather than assuming the whole stdout is JSON.
  const first = text.search(/[[{]/)
  if (first < 0) return null
  const last = Math.max(text.lastIndexOf('}'), text.lastIndexOf(']'))
  if (last <= first) return null
  try {
    return JSON.parse(text.slice(first, last + 1))
  } catch {
    return null
  }
}

/** Best-effort extraction: the field name has varied across wrangler releases. */
function extractVersionId(value) {
  if (!value) return null
  const candidates = []
  const walk = (node) => {
    if (!node || typeof node !== 'object') return
    for (const [key, val] of Object.entries(node)) {
      if (/^(id|version_id|versionId)$/i.test(key) && typeof val === 'string' && val.length > 8) {
        candidates.push(val)
      }
      walk(val)
    }
  }
  walk(value)
  return candidates[0] ?? null
}

function readRecord() {
  if (!existsSync(RECORD)) {
    return { schema: 'avenize.release-rollback-targets.v1', entries: [] }
  }
  try {
    const parsed = JSON.parse(readFileSync(RECORD, 'utf8'))
    if (parsed && Array.isArray(parsed.entries)) return parsed
  } catch {
    // A corrupt record must not be silently overwritten with a fresh one, or
    // the history it holds is lost. Preserve it and start a new file.
    const backup = `${RECORD}.corrupt-${Date.now()}`
    try {
      appendFileSync(backup, readFileSync(RECORD, 'utf8'))
    } catch {
      /* best effort */
    }
    console.error(`rollback-target: record unreadable, preserved at ${backup}`)
  }
  return { schema: 'avenize.release-rollback-targets.v1', entries: [] }
}

function main() {
  const sha = process.env.GITHUB_SHA || null
  const runId = process.env.GITHUB_RUN_ID || null
  const actor = process.env.GITHUB_ACTOR || null
  const entry = {
    captured_at: new Date().toISOString(),
    new_release_sha: sha,
    workflow_run_id: runId,
    actor,
    previous_version_id: null,
    previous_version_source: null,
    previous_version_created_at: null,
    note: null,
  }

  if (!process.env.CLOUDFLARE_API_TOKEN || !process.env.CLOUDFLARE_ACCOUNT_ID) {
    entry.note =
      'no credentials available; the previous version id was NOT captured. ' +
      'Recovery must resolve the target manually (see the runbook, "missing target").'
    console.error(`rollback-target: ${entry.note}`)
  } else {
    try {
      const status = parseJson(run(['deployments', 'status', '--json']))
      let versionId = extractVersionId(status)
      if (!versionId) {
        const list = parseJson(run(['deployments', 'list', '--json']))
        versionId = extractVersionId(list)
        if (versionId) entry.previous_version_source = 'deployments list'
      } else {
        entry.previous_version_source = 'deployments status'
      }
      entry.previous_version_id = versionId
      if (!versionId) {
        entry.note =
          'wrangler returned no parseable version id; verify the pinned CLI output shape. ' +
          'Recovery must resolve the target manually.'
        console.error(`rollback-target: ${entry.note}`)
      } else {
        console.log(`rollback-target: previous production version = ${versionId}`)
      }
    } catch (error) {
      entry.note = `capture failed: ${String(error?.message ?? error).slice(0, 300)}`
      console.error(`rollback-target: ${entry.note}`)
    }
  }

  const record = readRecord()
  // Never overwrite the last known-good reference with a failed capture: the
  // value that matters in an incident is the most recent one that WAS captured.
  const lastGood = [...record.entries].reverse().find((e) => e.previous_version_id)
  if (!entry.previous_version_id && lastGood) {
    entry.last_known_good_version_id = lastGood.previous_version_id
    entry.last_known_good_captured_at = lastGood.captured_at
  }
  record.entries.push(entry)
  // Bounded: keep the file reviewable. 100 promotions is far more history than
  // recovery needs, and the file is read by humans during an incident.
  if (record.entries.length > 100) record.entries = record.entries.slice(-100)

  mkdirSync(dirname(RECORD), { recursive: true })
  writeFileSync(RECORD, `${JSON.stringify(record, null, 2)}\n`)
  console.log(`rollback-target: recorded in ${RECORD.replace(ROOT + '/', '')}`)

  // Surface in the run summary so the operator sees the target at promotion
  // time, not only when they need it.
  if (process.env.GITHUB_STEP_SUMMARY) {
    const lines = [
      '### Rollback target',
      '',
      entry.previous_version_id
        ? `- Previous production version: \`${entry.previous_version_id}\``
        : '- **Not captured** — recovery must resolve the target manually.',
      entry.last_known_good_version_id
        ? `- Last known-good from an earlier promotion: \`${entry.last_known_good_version_id}\``
        : '',
      '',
      'To roll back: `npx --yes wrangler@4.133.0 rollback <version-id>`',
      '',
    ].filter(Boolean)
    appendFileSync(process.env.GITHUB_STEP_SUMMARY, lines.join('\n') + '\n')
  }

  process.exit(0)
}

main()
