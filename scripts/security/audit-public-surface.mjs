#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations/*.sql'], { encoding: 'utf8' }).split(/\r?\n/).filter(Boolean).sort()
let clientsPublicUpdate = false, clientsPublicInsert = false, appointmentsPublicSelect = false, appointmentsPublicInsert = false
let publicBookingPageRpc = false, publicBookingAvailabilityRpc = false, publicBookingWriteRpc = false
const revoked = new Set()
for (const file of migrations) {
  const text = readFileSync(file, 'utf8')
  if (/CREATE OR REPLACE FUNCTION public\.get_public_booking_page\s*\([\s\S]*?SECURITY DEFINER/i.test(text) && /GRANT EXECUTE ON FUNCTION public\.get_public_booking_page\(text\) TO anon/i.test(text)) publicBookingPageRpc = true
  if (/CREATE OR REPLACE FUNCTION public\.get_public_booking_availability\s*\([\s\S]*?RETURNS TABLE \(slot_index integer, available boolean\)[\s\S]*?SECURITY DEFINER/i.test(text) && /GRANT EXECUTE ON FUNCTION public\.get_public_booking_availability\(text, uuid, timestamptz\[\]\) TO anon/i.test(text)) publicBookingAvailabilityRpc = true
  if (/CREATE OR REPLACE FUNCTION public\.book_appointment_by_slug\s*\([\s\S]*?SECURITY DEFINER/i.test(text) && /GRANT EXECUTE ON FUNCTION public\.book_appointment_by_slug\(text, uuid, text, text, timestamptz, text, text, uuid\) TO anon/i.test(text)) publicBookingWriteRpc = true
  if (/DROP POLICY IF EXISTS\s+["']clients_public_update["']/i.test(text)) clientsPublicUpdate = false
  if (/CREATE POLICY\s+["']clients_public_update["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+UPDATE\s+TO\s+[^\n]*\banon\b/i.test(text)) clientsPublicUpdate = true
  if (/DROP POLICY IF EXISTS\s+["']clients_public_insert["']/i.test(text)) clientsPublicInsert = false
  if (/CREATE POLICY\s+["']clients_public_insert["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+INSERT/i.test(text)) clientsPublicInsert = true
  if (/DROP POLICY IF EXISTS\s+["']appointments_public_select_by_ref["']/i.test(text)) appointmentsPublicSelect = false
  if (/CREATE POLICY\s+["']appointments_public_select_by_ref["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+SELECT/i.test(text)) appointmentsPublicSelect = true
  if (/DROP POLICY IF EXISTS\s+["']appointments_public_insert["']/i.test(text)) appointmentsPublicInsert = false
  if (/CREATE POLICY\s+["']appointments_public_insert["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+INSERT/i.test(text)) appointmentsPublicInsert = true
  for (const table of ['appointments','businesses','clients','services','staff']) for (const verb of ['SELECT','INSERT','UPDATE','DELETE']) if (new RegExp(`REVOKE\\s+${verb}\\s+ON\\s+TABLE\\s+public\\.${table}\\s+FROM\\s+anon`, 'i').test(text)) revoked.add(`${table}:${verb}`)
}
const publicBookingPage = readFileSync('src/pages/PublicAppointments.tsx', 'utf8')
const publicBookingDirectTableRead = /\\.from\\s*\\(\\s*['"](?:businesses|services|staff|appointments|clients)['"]\\s*\\)/i.test(publicBookingPage)
const failures = []
if (publicBookingDirectTableRead) failures.push('public booking UI still reads tenant tables directly instead of scoped RPCs')
if (!/\\.rpc\\s*\\(\\s*['"]get_public_booking_page['"]/i.test(publicBookingPage)) failures.push('public booking UI does not use the scoped booking-page RPC')
if (!/\\.rpc\\s*\\(\\s*['"]get_public_booking_availability['"]/i.test(publicBookingPage)) failures.push('public booking UI does not use the slot-only availability RPC')
if (clientsPublicUpdate) failures.push('clients: anonymous UPDATE policy remains active')
if (clientsPublicInsert) failures.push('clients: anonymous INSERT policy remains active')
if (appointmentsPublicSelect) failures.push('appointments: broad anonymous SELECT policy remains active')
if (appointmentsPublicInsert) failures.push('appointments: anonymous INSERT policy remains active')
if (!publicBookingPageRpc) failures.push('public booking page RPC is missing or not explicitly executable by anon')
if (!publicBookingAvailabilityRpc) failures.push('public booking availability RPC is missing or not explicitly executable by anon')
if (!publicBookingWriteRpc) failures.push('public booking write RPC is missing or not explicitly executable by anon')
for (const required of ['appointments:SELECT','appointments:INSERT','businesses:SELECT','clients:INSERT','clients:UPDATE','services:SELECT','staff:SELECT']) if (!revoked.has(required)) failures.push(`${required}: anonymous privilege has not been explicitly revoked`)
if (failures.length) { console.error('SECURITY: public-surface audit failed:'); failures.forEach(f => console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: public-surface audit passed — public booking is RPC-scoped and anonymous access to tenant booking tables is explicitly closed.')
