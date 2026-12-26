#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations/*.sql'], { encoding: 'utf8' }).split(/\r?\n/).filter(Boolean).sort()
let clientsPublicUpdate = false, clientsPublicInsert = false, appointmentsPublicSelect = false, appointmentsPublicInsert = false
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
  for (const table of ['appointments','businesses','clients','services','staff']) for (const verb of ['SELECT','INSERT','UPDATE','DELETE']) if (new RegExp(`REVOKE\\s+${verb}\\s+ON\\s+TABLE\\s+public\\.${table}\\s+FROM\\s+anon`, 'i').test(text)) revoked.add(`${table}:${verb}`)
}
const publicBookingPage = readFileSync('src/pages/PublicAppointments.tsx', 'utf8')
const allMigrationSql = migrations.map(file => readFileSync(file, 'utf8')).join('\n')
const hasPublicBookingPageRpc = /CREATE OR REPLACE FUNCTION public\.get_public_booking_page\s*\(/i.test(allMigrationSql)
const hasPublicAvailabilityRpc = /CREATE OR REPLACE FUNCTION public\.get_public_booking_availability\s*\(/i.test(allMigrationSql)
const publicBookingUsesRpc = /supabase\.rpc\(['"]get_public_booking_page['"]/.test(publicBookingPage)
  && /supabase\.rpc\(['"]get_public_booking_availability['"]/.test(publicBookingPage)
const publicBookingUsesDirectTables = /supabase\s*\.from\(\s*['"](?:businesses|clients|appointments|services|staff)['"]\s*\)/.test(publicBookingPage)
const businessesTenantScoped = /CREATE POLICY businesses_member_select[\s\S]{0,800}?get_current_accessible_businesses/i.test(allMigrationSql)
const servicesTenantScoped = /CREATE POLICY services_business_select[\s\S]{0,800}?TO authenticated[\s\S]{0,500}?get_current_accessible_businesses/i.test(allMigrationSql)
const failures = []
if (!hasPublicBookingPageRpc || !hasPublicAvailabilityRpc) failures.push('public booking read projections are missing')
if (!publicBookingUsesRpc || publicBookingUsesDirectTables) failures.push('public booking frontend is not RPC-only')
if (!businessesTenantScoped) failures.push('businesses table lacks hierarchy-aware member SELECT policy')
if (!servicesTenantScoped) failures.push('services table exposes direct reads beyond accessible business membership')
if (clientsPublicUpdate) failures.push('clients: anonymous UPDATE policy remains active')
if (clientsPublicInsert) failures.push('clients: anonymous INSERT policy remains active')
if (appointmentsPublicSelect) failures.push('appointments: broad anonymous SELECT policy remains active')
if (appointmentsPublicInsert) failures.push('appointments: anonymous INSERT policy remains active')
for (const required of ['appointments:SELECT','appointments:INSERT','businesses:SELECT','clients:INSERT','clients:UPDATE','services:SELECT','staff:SELECT']) if (!revoked.has(required)) failures.push(`${required}: anonymous privilege has not been explicitly revoked`)
if (failures.length) { console.error('SECURITY: public-surface audit failed:'); failures.forEach(f => console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: public-surface audit passed — public booking is RPC-scoped and anonymous access to tenant booking tables is explicitly closed.')
