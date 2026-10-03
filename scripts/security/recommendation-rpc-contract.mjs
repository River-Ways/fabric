#!/usr/bin/env node
import { readFile } from 'node:fs/promises'

const source = 'supabase/migrations/088_recommendation_outcome_loop.sql'
const sql = await readFile(source, 'utf8').catch(() => null)

if (!sql) {
  console.error(`Missing recommendation outcome migration: ${source}`)
  process.exit(1)
}

const names = [
  'acknowledge_recommendation',
  'set_recommendation_decision',
  'mark_recommendation_acted',
  'record_recommendation_outcome',
]

const findings = names.map((name) => {
  const start = sql.indexOf(`FUNCTION ${name}`)
  const end = start >= 0 ? sql.indexOf('$$ LANGUAGE', start) : -1
  const body = start >= 0 ? sql.slice(start, end >= 0 ? end : undefined) : ''
  const guarded = /auth\\.uid\\s*\\(\\)/i.test(body) || /get_current_staff\\s*\\(\\)/i.test(body)
  return { name, guarded }
})

const unguarded = findings.filter((f) => !f.guarded)
console.log(JSON.stringify({
  gate: 'RECOMMENDATION_RPC_AUTHORIZATION',
  status: unguarded.length ? 'REQUIRES_HARDENING' : 'PASS',
  source,
  findings,
}, null, 2))

// Diagnostic only: this does not certify production security.
process.exitCode = 0
