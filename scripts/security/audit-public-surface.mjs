#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations/*.sql'], { encoding: 'utf8' })
  .split(/\r?\n/)
  .filter(Boolean)
  .sort()

let clientsPublicUpdate = false
let clientsPublicInsert = false
let appointmentsPublicSelect = false
let appointmentsPublicInsert = false
let appointmentsAnonSelectRevoked = false
let clientsAnonUpdateRevoked = false
let appointmentsAnonInsertRevoked = false
let clientsAnonInsertRevoked = false

for (const file of migrations) {
  const text = readFileSync(file, 'utf8')

  if (/DROP POLICY IF EXISTS\s+["']clients_public_update["']/i.test(text)) clientsPublicUpdate = false
  if (/CREATE POLICY\s+["']clients_public_update["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+UPDATE\s+TO\s+[^\n]*\banon\b/i.test(text)) clientsPublicUpdate = true

  if (/DROP POLICY IF EXISTS\s+["']clients_public_insert["']/i.test(text)) clientsPublicInsert = false
  if (/CREATE POLICY\s+["']clients_public_insert["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+INSERT/i.test(text)) clientsPublicInsert = true

  if (/DROP POLICY IF EXISTS\s+["']appointments_public_select_by_ref["']/i.test(text)) appointmentsPublicSelect = false
  if (/CREATE POLICY\s+["']appointments_public_select_by_ref["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+SELECT/i.test(text)) appointmentsPublicSelect = true

  if (/DROP POLICY IF EXISTS\s+["']appointments_public_insert["']/i.test(text)) appointmentsPublicInsert = false
  if (/CREATE POLICY\s+["']appointments_public_insert["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+INSERT/i.test(text)) appointmentsPublicInsert = true

  if (/REVOKE\s+SELECT\s+ON\s+TABLE\s+public\.appointments\s+FROM\s+anon/i.test(text)) appointmentsAnonSelectRevoked = true
  if (/REVOKE\s+UPDATE\s+ON\s+TABLE\s+public\.clients\s+FROM\s+anon/i.test(text)) clientsAnonUpdateRevoked = true
  if (/REVOKE\s+INSERT\s+ON\s+TABLE\s+public\.appointments\s+FROM\s+anon/i.test(text)) appointmentsAnonInsertRevoked = true
  if (/REVOKE\s+INSERT\s+ON\s+TABLE\s+public\.clients\s+FROM\s+anon/i.test(text)) clientsAnonInsertRevoked = true
}

const failures = []
if (clientsPublicUpdate) failures.push('clients: anonymous UPDATE policy remains active')
if (clientsPublicInsert) failures.push('clients: anonymous INSERT policy remains active')
if (!clientsAnonUpdateRevoked) failures.push('clients: anonymous UPDATE privilege has not been explicitly revoked')
if (!clientsAnonInsertRevoked) failures.push('clients: anonymous INSERT privilege has not been explicitly revoked')
if (appointmentsPublicSelect) failures.push('appointments: broad anonymous SELECT policy remains active')
if (appointmentsPublicInsert) failures.push('appointments: anonymous INSERT policy remains active')
if (!appointmentsAnonSelectRevoked) failures.push('appointments: anonymous SELECT privilege has not been explicitly revoked')
if (!appointmentsAnonInsertRevoked) failures.push('appointments: anonymous INSERT privilege has not been explicitly revoked')

if (failures.length) {
  console.error('SECURITY: public-surface audit failed:')
  failures.forEach((finding) => console.error(`- ${finding}`))
  process.exit(1)
}

console.log('SECURITY: public-surface audit passed — public booking reads/writes are RPC-scoped and tenant appointment/client rows are not anonymously queryable or writable.')
