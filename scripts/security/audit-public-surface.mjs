#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations/*.sql'], { encoding: 'utf8' }).split(/\r?\n/).filter(Boolean).sort()
let clientsPublicUpdate = false, clientsPublicInsert = false, appointmentsPublicSelect = false, appointmentsPublicInsert = false, appointmentsPublicAvailabilityRead = false, appointmentsAnonSelectGrant = false, servicesBusinessMemberSelect = false
const revoked = new Set()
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
  if (/DROP POLICY IF EXISTS\s+["']?services_business_member_select["']?/i.test(text)) servicesBusinessMemberSelect = false
  if (/DROP POLICY IF EXISTS\s+["']?public_booking_availability_read["']?\s+ON\s+public\.appointments/i.test(text)) appointmentsPublicAvailabilityRead = false
  if (/CREATE POLICY\s+["']?public_booking_availability_read["']?\s+ON\s+public\.appointments/i.test(text)) appointmentsPublicAvailabilityRead = true
  if (/GRANT\s+SELECT(?:\s*\([^)]*\))?\s+ON\s+TABLE\s+public\.appointments\s+TO\s+[^;]*\b(?:anon|PUBLIC)\b/i.test(text)) appointmentsAnonSelectGrant = true
  if (/REVOKE\s+SELECT\s+ON\s+TABLE\s+public\.appointments\s+FROM\s+PUBLIC\s*,\s*anon/i.test(text)) appointmentsAnonSelectGrant = false
  if (/REVOKE\s+SELECT\s*\([^)]*\)\s+ON\s+TABLE\s+public\.appointments\s+FROM\s+PUBLIC\s*,\s*anon/i.test(text)) appointmentsAnonSelectGrant = false
  if (/CREATE POLICY\s+["']?services_business_member_select["']?\s+ON\s+public\.services[\s\S]{0,700}?FOR\s+SELECT\s+TO\s+authenticated[\s\S]{0,700}?business_id\s*=\s*\(SELECT\s+business_id\s+FROM\s+public\.get_current_staff\(\)\)/i.test(text)) servicesBusinessMemberSelect = true
  for (const table of ['appointments','businesses','clients','services','staff']) for (const verb of ['SELECT','INSERT','UPDATE','DELETE']) if (new RegExp(`REVOKE\\s+${verb}\\s+ON\\s+TABLE\\s+public\\.${table}\\s+FROM\\s+PUBLIC\\s*,\\s*anon`, 'i').test(text)) revoked.add(`${table}:${verb}`)
}
const failures = []
if (clientsPublicUpdate) failures.push('clients: anonymous UPDATE policy remains active')
if (clientsPublicInsert) failures.push('clients: anonymous INSERT policy remains active')
if (appointmentsPublicSelect) failures.push('appointments: broad anonymous SELECT policy remains active')
if (appointmentsPublicInsert) failures.push('appointments: anonymous INSERT policy remains active')
if (appointmentsPublicAvailabilityRead) failures.push('appointments: public availability SELECT policy remains active')
if (appointmentsAnonSelectGrant) failures.push('appointments: anonymous SELECT grant remains active; use the scoped availability RPC')
if (!servicesBusinessMemberSelect) failures.push('services: authenticated member SELECT policy is missing')
for (const required of ['appointments:SELECT','appointments:INSERT','businesses:SELECT','clients:INSERT','clients:UPDATE','services:SELECT','staff:SELECT']) if (!revoked.has(required)) failures.push(`${required}: anonymous privilege has not been explicitly revoked`)
if (failures.length) { console.error('SECURITY: public-surface audit failed:'); failures.forEach(f => console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: public-surface audit passed — public booking is RPC-scoped and anonymous access to tenant booking tables is explicitly closed.')
