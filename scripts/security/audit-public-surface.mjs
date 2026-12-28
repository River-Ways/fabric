#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations/*.sql'], { encoding: 'utf8' }).split(/\r?\n/).filter(Boolean).sort()
let clientsPublicUpdate = false, clientsPublicInsert = false, appointmentsPublicSelect = false, appointmentsPublicInsert = false
const revoked = new Set()
let allBookingTablePrivilegesRevoked = false
let bookingWriterHardened = false
let bookingWriterTenantGuarded = false
let bookingWriterClientSafe = false
let bookingPageFailsClosed = false
let userXpAnonRevoked = false
let userXpAuthenticatedPolicy = false
let currencyRpcGrantsScoped = false
for (const file of migrations) {
  const text = readFileSync(file, 'utf8')
  if (/REVOKE ALL ON TABLE public\.appointments, public\.businesses, public\.clients, public\.services, public\.staff FROM anon/i.test(text)) allBookingTablePrivilegesRevoked = true
  if (/REVOKE ALL ON TABLE public\.user_xp FROM anon/i.test(text)) userXpAnonRevoked = true
  if (/CREATE POLICY [\"']user_xp_own[\"']\s+ON public\.user_xp\s+FOR ALL\s+TO authenticated[\s\S]{0,300}?USING \(user_id = \(SELECT auth\.uid\(\)\)\)[\s\S]{0,200}?WITH CHECK \(user_id = \(SELECT auth\.uid\(\)\)\)/i.test(text)) userXpAuthenticatedPolicy = true
  if (/REVOKE ALL ON FUNCTION public\.convert_currency\(numeric, text, text\) FROM PUBLIC, anon/i.test(text)
      && /REVOKE ALL ON FUNCTION public\.get_exchange_rate\(text, text\) FROM PUBLIC, anon/i.test(text)
      && /GRANT EXECUTE ON FUNCTION public\.convert_currency\(numeric, text, text\) TO authenticated, service_role/i.test(text)
      && /GRANT EXECUTE ON FUNCTION public\.get_exchange_rate\(text, text\) TO authenticated, service_role/i.test(text)
      && /ALTER FUNCTION public\.convert_currency\(numeric, text, text\) SET search_path = ''/i.test(text)
      && /ALTER FUNCTION public\.get_exchange_rate\(text, text\) SET search_path = ''/i.test(text)) currencyRpcGrantsScoped = true
  if (/ALTER FUNCTION public\.book_appointment_by_slug[\s\S]{0,220}?SET search_path = ''/i.test(text) && /REVOKE ALL ON FUNCTION public\.book_appointment_by_slug[\s\S]{0,180}?FROM PUBLIC/i.test(text)) bookingWriterHardened = true
  if (/CREATE OR REPLACE FUNCTION public\.book_appointment_by_slug[\s\S]{0,5000}?staff member not available[\s\S]{0,500}?pg_advisory_xact_lock/i.test(text)) bookingWriterTenantGuarded = true
  if (/CREATE OR REPLACE FUNCTION public\.book_appointment_by_slug[\s\S]{0,6000}?appointment start time must be in the future[\s\S]{0,6000}?ON CONFLICT \(business_id, email\) DO NOTHING/i.test(text) && !/DO UPDATE SET business_name/i.test(text)) bookingWriterClientSafe = true
  if (/CREATE OR REPLACE FUNCTION public\.get_public_booking_page[\s\S]{0,1200}?IF p_business_slug IS NULL OR btrim\(p_business_slug\) = ''[\s\S]{0,250}?RETURN jsonb_build_object\('business', NULL, 'services', '\[\]'::jsonb\)/i.test(text)) bookingPageFailsClosed = true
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
if (/\.from\(\s*['"](?:businesses|services|staff|appointments|clients)['"]\s*\)/i.test(publicBookingPage)) {
  console.error('SECURITY: public booking page still performs direct tenant-table access')
  process.exit(1)
}
for (const rpc of ['get_public_booking_page', 'get_public_booking_availability', 'book_appointment_by_slug']) {
  if (!publicBookingPage.includes(rpc)) {
    console.error('SECURITY: public booking page is missing scoped RPC: ' + rpc)
    process.exit(1)
  }
}
const failures = []
if (!allBookingTablePrivilegesRevoked) failures.push('booking tables: anon has not been stripped of all table privileges')
if (!userXpAnonRevoked) failures.push('user_xp: anonymous table privileges have not been revoked')
if (!userXpAuthenticatedPolicy) failures.push('user_xp: authenticated owner-only policy has not been preserved')
if (!currencyRpcGrantsScoped) failures.push('currency SECURITY DEFINER helpers: PUBLIC/anon execution has not been revoked and authenticated/service_role grants restored')
if (!bookingWriterHardened) failures.push('booking writer RPC: PUBLIC execution or mutable search_path remains')
if (!bookingWriterTenantGuarded) failures.push('booking writer RPC: tenant staff validation or serialized overlap check is missing')
if (!bookingWriterClientSafe) failures.push('booking writer RPC: client profile overwrite or past appointment guard is missing')
if (!bookingPageFailsClosed) failures.push('public booking page RPC: generic route does not fail closed without an explicit tenant slug')
if (clientsPublicUpdate) failures.push('clients: anonymous UPDATE policy remains active')
if (clientsPublicInsert) failures.push('clients: anonymous INSERT policy remains active')
if (appointmentsPublicSelect) failures.push('appointments: broad anonymous SELECT policy remains active')
if (appointmentsPublicInsert) failures.push('appointments: anonymous INSERT policy remains active')
for (const required of ['appointments:SELECT','appointments:INSERT','businesses:SELECT','clients:INSERT','clients:UPDATE','services:SELECT','staff:SELECT']) if (!revoked.has(required)) failures.push(`${required}: anonymous privilege has not been explicitly revoked`)
if (failures.length) { console.error('SECURITY: public-surface audit failed:'); failures.forEach(f => console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: public-surface audit passed — public booking is RPC-scoped, anonymous tenant and user XP table access is closed, and currency SECURITY DEFINER execution is scoped.')
