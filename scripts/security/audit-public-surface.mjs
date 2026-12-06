#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations/*.sql'], { encoding: 'utf8' }).split(/\r?\n/).filter(Boolean).sort()
let clientsPublicUpdate = false, clientsPublicInsert = false, appointmentsPublicSelect = false, appointmentsPublicInsert = false, invitesPublicReadPolicyDropped = false, invitesTableAccessRevoked = false
const revoked = new Set()
for (const file of migrations) {
  const text = readFileSync(file, 'utf8')
  if (/DROP POLICY IF EXISTS\s+["']Invites viewable by token or business["']/i.test(text)) invitesPublicReadPolicyDropped = true
  if (/REVOKE ALL ON TABLE public\.invites FROM anon,\s*authenticated/i.test(text)) invitesTableAccessRevoked = true
  if (/DROP POLICY IF EXISTS\s+["']clients_public_update["']/i.test(text)) clientsPublicUpdate = false
  if (/CREATE POLICY\s+["']clients_public_update["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+UPDATE\s+TO\s+[^\n]*\banon\b/i.test(text)) clientsPublicUpdate = true
  if (/DROP POLICY IF EXISTS\s+["']clients_public_insert["']/i.test(text)) clientsPublicInsert = false
  if (/CREATE POLICY\s+["']clients_public_insert["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+INSERT/i.test(text)) clientsPublicInsert = true
  if (/DROP POLICY IF EXISTS\s+["']appointments_public_select_by_ref["']/i.test(text)) appointmentsPublicSelect = false
  if (/CREATE POLICY\s+["']appointments_public_select_by_ref["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+SELECT/i.test(text)) appointmentsPublicSelect = true
  if (/DROP POLICY IF EXISTS\s+["']appointments_public_insert["']/i.test(text)) appointmentsPublicInsert = false
  if (/CREATE POLICY\s+["']appointments_public_insert["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+INSERT/i.test(text)) appointmentsPublicInsert = true
  for (const table of ['appointments','businesses','clients','services','staff']) for (const verb of ['SELECT','INSERT','UPDATE','DELETE']) if (new RegExp(`REVOKE\s+${verb}\s+ON\s+TABLE\s+public\.${table}\s+FROM\s+anon`, 'i').test(text)) revoked.add(`${table}:${verb}`)
}
for (const table of ['appointments','businesses','clients','services','staff']) {
  for (const verb of ['SELECT','INSERT','UPDATE','DELETE']) {
    const statement = `REVOKE ${verb} ON TABLE public.${table} FROM anon`
    if (migrations.some(file => readFileSync(file, 'utf8').includes(statement))) revoked.add(`${table}:${verb}`)
  }
}
const failures = []
const publicBookingSource = readFileSync('src/pages/PublicAppointments.tsx', 'utf8')
if (/supabase\s*\.from\(\s*['"](?:appointments|businesses|clients|services|staff)['"]\s*\)/i.test(publicBookingSource)) {
  failures.push('public booking page still queries a tenant table directly')
}
for (const rpc of ['get_public_booking_page', 'get_public_booking_availability', 'book_appointment_by_slug']) {
  if (!publicBookingSource.includes(rpc)) failures.push(`public booking page is missing required RPC: ${rpc}`)
}
const inviteSource = readFileSync('src/lib/businessOS.ts', 'utf8')
const inviteEmailSource = readFileSync('supabase/functions/email-service/index.ts', 'utf8')
if (/supabase\s*\.from\(\s*['"]invites['"]\s*\)/i.test(inviteSource)) {
  failures.push('client code still reads the invites table directly')
}
if (!invitesPublicReadPolicyDropped) failures.push('the unconditional public invitation read policy has not been dropped')
if (!invitesTableAccessRevoked) failures.push('direct anon/authenticated invites table access has not been revoked')
for (const rpc of ['list_pending_invites', 'get_invite_join_url', 'queue_invite_email']) {
  if (!inviteSource.includes(rpc)) failures.push(`invitation client is missing authorised RPC: ${rpc}`)
}
if (!inviteEmailSource.includes("event.payload?.invite_id") || !inviteEmailSource.includes("renderData.invite_url")) {
  failures.push('email service does not resolve invitation links from a protected invite reference')
}
if (clientsPublicUpdate) failures.push('clients: anonymous UPDATE policy remains active')
if (clientsPublicInsert) failures.push('clients: anonymous INSERT policy remains active')
if (appointmentsPublicSelect) failures.push('appointments: broad anonymous SELECT policy remains active')
if (appointmentsPublicInsert) failures.push('appointments: anonymous INSERT policy remains active')
for (const required of ['appointments:SELECT','appointments:INSERT','businesses:SELECT','clients:INSERT','clients:UPDATE','services:SELECT','staff:SELECT']) if (!revoked.has(required)) failures.push(`${required}: anonymous privilege has not been explicitly revoked`)
if (failures.length) { console.error('SECURITY: public-surface audit failed:'); failures.forEach(f => console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: public-surface audit passed — public booking is RPC-scoped and anonymous access to tenant booking tables is explicitly closed.')
