#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations/*.sql'], { encoding: 'utf8' })
  .split(/\r?\n/)
  .filter(Boolean)
  .sort()

const revoked = new Set()
const revokedAll = new Set()
const latestPolicyRoles = new Map()
const protectedPolicies = new Map([
  ['businesses_own_select', 'businesses'],
  ['businesses_own_update', 'businesses'],
  ['staff_business_select', 'staff'],
  ['staff_self_update', 'staff'],
  ['staff_admin_manage', 'staff'],
  ['clients_business_select', 'clients'],
  ['clients_business_modify', 'clients'],
  ['services_business_select', 'services'],
  ['services_business_modify', 'services'],
  ['appointments_business_select', 'appointments'],
  ['appointments_business_modify', 'appointments'],
])

let clientsPublicUpdate = false
let clientsPublicInsert = false
let appointmentsPublicSelect = false
let appointmentsPublicInsert = false
let bookingMigrationText = ''
let staffPrivacyMigrationText = ''

for (const file of migrations) {
  const sql = readFileSync(file, 'utf8')

  if (file.endsWith('20261226170000_secure_internal_appointment_booking.sql')) {
    bookingMigrationText = sql
  }
  if (file.endsWith('zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql')) {
    staffPrivacyMigrationText = sql
  }

  if (/DROP POLICY IF EXISTS\s+["']clients_public_update["']/i.test(sql)) clientsPublicUpdate = false
  if (/CREATE POLICY\s+["']clients_public_update["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+UPDATE\s+TO\s+[^\n]*\banon\b/i.test(sql)) clientsPublicUpdate = true
  if (/DROP POLICY IF EXISTS\s+["']clients_public_insert["']/i.test(sql)) clientsPublicInsert = false
  if (/CREATE POLICY\s+["']clients_public_insert["']\s+ON\s+public\.clients[\s\S]{0,500}?FOR\s+INSERT/i.test(sql)) clientsPublicInsert = true
  if (/DROP POLICY IF EXISTS\s+["']appointments_public_select_by_ref["']/i.test(sql)) appointmentsPublicSelect = false
  if (/CREATE POLICY\s+["']appointments_public_select_by_ref["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+SELECT/i.test(sql)) appointmentsPublicSelect = true
  if (/DROP POLICY IF EXISTS\s+["']appointments_public_insert["']/i.test(sql)) appointmentsPublicInsert = false
  if (/CREATE POLICY\s+["']appointments_public_insert["']\s+ON\s+public\.appointments[\s\S]{0,500}?FOR\s+INSERT/i.test(sql)) appointmentsPublicInsert = true

  for (const table of ['appointments', 'businesses', 'clients', 'services', 'staff']) {
    for (const verb of ['SELECT', 'INSERT', 'UPDATE', 'DELETE']) {
      if (new RegExp('REVOKE\\s+' + verb + '\\s+ON\\s+TABLE\\s+public\\.' + table + '\\s+FROM\\s+anon\\b', 'i').test(sql)) {
        revoked.add(table + ':' + verb)
      }
    }
  }

  for (const match of sql.matchAll(/REVOKE\s+ALL(?:\s+PRIVILEGES)?\s+ON\s+TABLE\s+public\.([a-z0-9_]+)\s+FROM\s+anon\s*,\s*PUBLIC/gi)) {
    revokedAll.add(match[1].toLowerCase())
  }

  const events = []
  const dropPattern = /DROP\s+POLICY\s+IF\s+EXISTS\s+["']?([a-z0-9_]+)["']?\s+ON\s+public\.([a-z0-9_]+)\s*;/gi
  const createPattern = /CREATE\s+POLICY\s+["']?([a-z0-9_]+)["']?\s+ON\s+public\.([a-z0-9_]+)([\s\S]*?);/gi

  for (const match of sql.matchAll(dropPattern)) {
    if (protectedPolicies.get(match[1]) === match[2].toLowerCase()) {
      events.push({ index: match.index, name: match[1], dropped: true })
    }
  }
  for (const match of sql.matchAll(createPattern)) {
    if (protectedPolicies.get(match[1]) === match[2].toLowerCase()) {
      events.push({
        index: match.index,
        name: match[1],
        dropped: false,
        authenticated: /\bTO\s+authenticated\b/i.test(match[3]),
      })
    }
  }

  events.sort((a, b) => a.index - b.index)
  for (const event of events) {
    if (event.dropped) latestPolicyRoles.delete(event.name)
    else latestPolicyRoles.set(event.name, event.authenticated)
  }
}

const failures = []

if (clientsPublicUpdate) failures.push('clients: anonymous UPDATE policy remains active')
if (clientsPublicInsert) failures.push('clients: anonymous INSERT policy remains active')
if (appointmentsPublicSelect) failures.push('appointments: broad anonymous SELECT policy remains active')
if (appointmentsPublicInsert) failures.push('appointments: anonymous INSERT policy remains active')

for (const required of [
  'appointments:SELECT',
  'appointments:INSERT',
  'businesses:SELECT',
  'clients:INSERT',
  'clients:UPDATE',
  'services:SELECT',
  'staff:SELECT',
]) {
  if (!revoked.has(required)) failures.push(required + ': anonymous privilege has not been explicitly revoked')
}

for (const table of ['appointments', 'businesses', 'clients', 'services', 'staff']) {
  if (!revokedAll.has(table)) failures.push('Anonymous/PUBLIC table privileges have not been fully revoked: ' + table)
}

for (const [policy, table] of protectedPolicies) {
  if (latestPolicyRoles.get(policy) !== true) {
    failures.push('Tenant policy must be explicitly TO authenticated: ' + table + '.' + policy)
  }
}

if (!bookingMigrationText) {
  failures.push('Authenticated appointment booking hardening migration is missing')
} else {
  if (!/IF\s+auth\.uid\(\)\s+IS\s+NULL/i.test(bookingMigrationText)) {
    failures.push('Appointment booking RPC does not require an authenticated caller')
  }
  if (!/get_current_accessible_businesses\(\)/i.test(bookingMigrationText)) {
    failures.push('Appointment booking RPC does not verify accessible-business membership')
  }
  if (!/INSERT\s+INTO\s+public\.clients\s*\(\s*business_id\s*,\s*name\s*,\s*email\s*,\s*phone\s*\)/i.test(bookingMigrationText)) {
    failures.push('Appointment booking RPC client insert does not match the canonical clients schema')
  }
  if (!/REVOKE\s+EXECUTE\s+ON\s+FUNCTION\s+public\.book_appointment_by_slug[\s\S]*?FROM\s+PUBLIC\s*,\s*anon/i.test(bookingMigrationText)) {
    failures.push('Appointment booking RPC is not explicitly closed to PUBLIC and anon')
  }
  if (!/GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+public\.book_appointment_by_slug[\s\S]*?TO\s+authenticated/i.test(bookingMigrationText)) {
    failures.push('Appointment booking RPC is not explicitly granted to authenticated staff')
  }
  if (!/CREATE\s+TRIGGER\s+guard_staff_self_profile_update[\s\S]*?EXECUTE\s+FUNCTION\s+public\.guard_staff_self_profile_update\(\)/i.test(bookingMigrationText)) {
    failures.push('Staff self-update privilege-escalation trigger is missing')
  }
  if (!/CREATE\s+OR\s+REPLACE\s+FUNCTION\s+public\.guard_staff_self_profile_update\(\)[\s\S]*?SECURITY\s+DEFINER/i.test(bookingMigrationText)) {
    failures.push('Staff self-update guard is not a hardened SECURITY DEFINER trigger function')
  }
  for (const field of [
    'id', 'business_id', 'user_id', 'email', 'role', 'created_at', 'updated_at',
    'is_active', 'deactivated_at', 'deactivated_by', 'deactivation_reason',
    'active', 'member_kind', 'is_beta_tester', 'active_role',
  ]) {
    const directPattern = new RegExp('NEW\\.' + field + '\\s+IS\\s+DISTINCT\\s+FROM\\s+OLD\\.' + field, 'i')
    const jsonbPattern = new RegExp(
      "\\(\\s*to_jsonb\\(NEW\\)\\s*->\\s*['\"]" + field + "['\"]\\s*\\)\\s+IS\\s+DISTINCT\\s+FROM\\s+\\(\\s*to_jsonb\\(OLD\\)\\s*->\\s*['\"]" + field + "['\"]\\s*\\)",
      'i',
    )
    if (!directPattern.test(bookingMigrationText) && !jsonbPattern.test(bookingMigrationText)) {
      failures.push('Staff self-update guard does not protect ' + field)
    }
  }
  if (!/REVOKE\s+ALL\s+ON\s+FUNCTION\s+public\.guard_staff_self_profile_update\(\)\s+FROM\s+PUBLIC,\s*anon,\s*authenticated/i.test(bookingMigrationText)) {
    failures.push('Staff self-update trigger function is executable by untrusted application roles')
  }
  for (const field of ['name', 'role', 'business_id', 'user_id', 'onboarding_completed', 'is_active', 'active_role']) {
    const protectedField = new RegExp('NEW\\.' + field + '\\s+IS\\s+DISTINCT\\s+FROM\\s+OLD\\.' + field, 'i')
    if (!protectedField.test(bookingMigrationText)) failures.push('Staff self-update trigger does not protect ' + field)
  }
  if (/GRANT\s+SELECT\s+ON\s+TABLE\s+public\.staff\s+TO\s+authenticated/i.test(bookingMigrationText)) {
    failures.push('Appointment security migration restores table-wide staff SELECT and would expose HR-sensitive columns')
  }
  if (!/REVOKE\s+SELECT\s+ON\s+TABLE\s+public\.staff\s+FROM\s+authenticated/i.test(bookingMigrationText)
      || !/GRANT\s+SELECT\s*\([\s\S]*?\)\s+ON\s+TABLE\s+public\.staff\s+TO\s+authenticated/i.test(bookingMigrationText)) {
    failures.push('Staff directory column-level SELECT grants are not established by the forward migration')
  }
  for (const functionName of ['staff_visible_birthdays', 'staff_hr_sensitive']) {
    const functionPattern = new RegExp('CREATE\\s+OR\\s+REPLACE\\s+FUNCTION\\s+public\\.' + functionName + '\\([\\s\\S]*?SECURITY\\s+DEFINER', 'i')
    if (!functionPattern.test(bookingMigrationText)) failures.push('Staff privacy projection is missing or not SECURITY DEFINER: ' + functionName)
  }
  if (!staffPrivacyMigrationText || /functional_role_id/.test(staffPrivacyMigrationText)) {
    failures.push('Staff directory privacy migration does not match the canonical staff schema')
  }
  const staffColumnsSource = readFileSync('src/lib/staffColumns.ts', 'utf8')
  if (/functional_role_id/.test(staffColumnsSource)) {
    failures.push('Staff directory projection references non-existent staff.functional_role_id')
  }
}

if (failures.length) {
  console.error('SECURITY: public-surface audit failed:')
  failures.forEach(failure => console.error('- ' + failure))
  process.exit(1)
}

console.log('SECURITY: public-surface audit passed — anonymous tenant-table access is closed and appointment creation is authenticated, tenant-scoped, and validated.')
