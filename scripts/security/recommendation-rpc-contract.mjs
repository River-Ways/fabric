#!/usr/bin/env node
import { readFile } from 'node:fs/promises'

const migration = 'supabase/migrations/20261003140000_harden_recommendation_rpc_authorization.sql'
const required = [
  'acknowledge_recommendation',
  'set_recommendation_decision',
  'mark_recommendation_acted',
  'record_recommendation_outcome',
]

const sql = await readFile(migration, 'utf8').catch(() => null)
if (!sql) {
  console.error(`Missing required security migration: ${migration}`)
  process.exit(1)
}

const failures = []
for (const name of required) {
  const start = sql.indexOf(`FUNCTION public.${name}`)
  if (start < 0) {
    failures.push(`${name}: definition missing`)
    continue
  }

  const end = sql.indexOf('$$ LANGUAGE plpgsql SECURITY DEFINER', start)
  const body = end >= 0 ? sql.slice(start, end) : sql.slice(start)
  if (!/auth\\.uid\\(\\)/i.test(body) && !/get_current_staff\\s*\\(\\)/i.test(body)) {
    failures.push(`${name}: no caller/tenant authorization check`)
  }
  if (!/not authorized for business/i.test(body)) {
    failures.push(`${name}: expected fail-closed authorization error is missing`)
  }
}

if (failures.length) {
  console.error('Recommendation RPC authorization contract FAILED')
  for (const failure of failures) console.error(`- ${failure}`)
  process.exit(1)
}

console.log('Recommendation RPC authorization contract PASS')
console.log(`Verified: ${required.join(', ')}`)
