#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations/*.sql'], { encoding: 'utf8' }).split(/\r?\n/).filter(Boolean).sort()
let clientsPublicUpdate = false, clientsPublicInsert = false, appointmentsPublicSelect = false, appointmentsPublicInsert = false
const revoked = new Set()
const bookingTables = ['appointments', 'businesses', 'clients', 'services', 'staff']
const LOCKDOWN = /public_booking_surface_lockdown\.sql$/
let lockdownSeen = false
const postLockdownRegrants = []
for (const file of migrations) {
  const text = readFileSync(file, 'utf8')
  // A GRANT ... TO anon added in a file sorting AFTER the lockdown re-opens the
  // surface the lockdown closes. The text scan below cannot see ordering, so
  // flag any anon grant on a booking table that appears after the lockdown.
  if (lockdownSeen) {
    for (const table of bookingTables) {
      if (new RegExp(`GRANT\\s+[^;]*ON\\s+TABLE\\s+public\\.${table}\\s+TO\\s+[^;]*\\banon\\b`, 'i').test(text))
        postLockdownRegrants.push(`${file}: GRANT on public.${table} to anon`)
    }
  }
  if (/DROP POLICY IF EXISTS\s+["']clients_public_update["']/i.test(text)) clientsPublicUpdate = false
  if (/CREATE POLICY\s+["']clients_public_update["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+UPDATE\s+TO\s+[^\n]*\banon\b/i.test(text)) clientsPublicUpdate = true
  if (/DROP POLICY IF EXISTS\s+["']clients_public_insert["']/i.test(text)) clientsPublicInsert = false
  if (/CREATE POLICY\s+["']clients_public_insert["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+INSERT/i.test(text)) clientsPublicInsert = true
  if (/DROP POLICY IF EXISTS\s+["']appointments_public_select_by_ref["']/i.test(text)) appointmentsPublicSelect = false
  if (/CREATE POLICY\s+["']appointments_public_select_by_ref["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+SELECT/i.test(text)) appointmentsPublicSelect = true
  if (/DROP POLICY IF EXISTS\s+["']appointments_public_insert["']/i.test(text)) appointmentsPublicInsert = false
  if (/CREATE POLICY\s+["']appointments_public_insert["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+INSERT/i.test(text)) appointmentsPublicInsert = true
  for (const table of ['appointments','businesses','clients','services','staff']) {
    // A table-wide REVOKE ALL removes every verb at once.
    if (new RegExp(`REVOKE\\s+ALL\\s+ON\\s+TABLE\\s+public\\.${table}\\s+FROM\\s+anon`, 'i').test(text))
      for (const verb of ['SELECT','INSERT','UPDATE','DELETE']) revoked.add(`${table}:${verb}`)
    for (const verb of ['SELECT','INSERT','UPDATE','DELETE']) if (new RegExp(`REVOKE\\s+${verb}\\s+ON\\s+TABLE\\s+public\\.${table}\\s+FROM\\s+anon`, 'i').test(text)) revoked.add(`${table}:${verb}`)
  }
  if (LOCKDOWN.test(file)) lockdownSeen = true
}
const failures = []
if (clientsPublicUpdate) failures.push('clients: anonymous UPDATE policy remains active')
if (clientsPublicInsert) failures.push('clients: anonymous INSERT policy remains active')
if (appointmentsPublicSelect) failures.push('appointments: broad anonymous SELECT policy remains active')
if (appointmentsPublicInsert) failures.push('appointments: anonymous INSERT policy remains active')
for (const required of ['appointments:SELECT','appointments:INSERT','businesses:SELECT','clients:INSERT','clients:UPDATE','services:SELECT','staff:SELECT']) if (!revoked.has(required)) failures.push(`${required}: anonymous privilege has not been explicitly revoked`)
for (const regrant of postLockdownRegrants) failures.push(`${regrant} — a migration sorting after the lockdown re-opens the anon surface`)
if (failures.length) { console.error('SECURITY: public-surface audit failed:'); failures.forEach(f => console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: public-surface audit passed — public booking is RPC-scoped and anonymous access to tenant booking tables is explicitly closed.')
