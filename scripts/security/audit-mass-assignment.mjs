#!/usr/bin/env node
//
// Mass-assignment privilege audit.
//
// This gate exists because the organization/announcement pages write with
// object spreads, so a crafted request could otherwise rewrite ownership
// columns (`id`, `business_id`), flip soft-delete state, forge `author_id` /
// `status`, or inflate `view_count`.
//
// IMPORTANT — why the assertions look like this:
// A column-level REVOKE does NOT protect anything while a table-level GRANT is
// still held, because PostgreSQL treats table privileges as the superset and
// they override column privileges. That was verified directly:
//
//   GRANT UPDATE ON t TO authenticated;
//   REVOKE UPDATE (business_id) ON t FROM authenticated;  -- no effect
//   SET ROLE authenticated; UPDATE t SET business_id = ...;  -- succeeds
//
// So requiring only `REVOKE UPDATE (<cols>)` would let this gate pass on
// migrations that provide no protection at all. Instead the gate asserts the
// controls that actually hold: the table-wide privilege is withdrawn first and
// only an explicit editable-column allowlist is granted back.
//
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const root = process.cwd()
const migration = join(
  root,
  'supabase',
  'migrations',
  '20260914190000_harden_mass_assignment_column_privileges.sql',
)
const sourceFiles = ['src/pages/Organization.tsx', 'src/pages/Announcements.tsx', 'src/pages/Recruitment.tsx', 'src/pages/MaintenanceRequests.tsx']
const sql = readFileSync(migration, 'utf8')

const floors = {
  departments: ['name'],
  teams: ['name'],
  announcements: ['title', 'content'],
}

const stripComments = (text) => text.replace(/--[^\n]*/g, '')

function tableBlock(table) {
  const body = stripComments(sql)
  const marker = `public.${table}`
  const grantRe = new RegExp(
    `GRANT\\s+(INSERT|UPDATE)\\s*\\(([^)]*)\\)\\s*ON\\s+TABLE\\s+${marker.replace('.', '\\.')}\\s+TO\\s+authenticated`,
    'gi',
  )
  const grants = { INSERT: null, UPDATE: null }
  let match
  while ((match = grantRe.exec(body)) !== null) {
    grants[match[1].toUpperCase()] = match[2]
  }
  // A residual table-wide INSERT/UPDATE grant still overrides the allowlist.
  // `DELETE`/`SELECT` are intentionally not checked: they are not column
  // scoped, so a table-wide DELETE grant cannot defeat a column allowlist.
  // The `[^;(]*` guard is deliberate: written as `[^;]*` this pattern would also
  // match a legitimate column grant, e.g. "GRANT INSERT (name) ON TABLE t ...".
  const tableGrant = new RegExp(
    `GRANT\\s+(?:INSERT|UPDATE|ALL)[^;(]*ON\\s+(?:TABLE\\s+)?${marker.replace('.', '\\.')}\\s+TO\\s+(?:anon\\s*,\\s*)?authenticated`,
    'i',
  ).test(body)
  return { grants, tableGrant, body }
}

const failures = []

for (const [table, floor] of Object.entries(floors)) {
  const { grants, tableGrant, body } = tableBlock(table)

  // 1. The table-wide grant must be withdrawn, or any column revoke is moot.
  for (const privilege of ['INSERT', 'UPDATE']) {
    const revoked = new RegExp(
      `REVOKE[^;]*\\b${privilege}\\b[^;]*ON\\s+TABLE\\s+public\\.${table}[^;]*FROM[^;]*authenticated`,
      'i',
    ).test(body)
    if (!revoked) {
      failures.push(`${table}: table-wide ${privilege} is never revoked from authenticated, so column privileges cannot protect it`)
    }
  }

  // 2. Legitimate edits must remain possible, or the boundary breaks the app.
  for (const privilege of ['INSERT', 'UPDATE']) {
    if (!grants[privilege]) {
      failures.push(`${table}: no column-level ${privilege} grant to authenticated — legitimate writes would break`)
      continue
    }
    for (const column of floor) {
      if (!new RegExp(`\\b${column}\\b`).test(grants[privilege])) {
        failures.push(`${table}: ${privilege} allowlist omits editable column "${column}"`)
      }
    }
    for (const column of ['business_id', 'is_active', 'author_id', 'status', 'view_count', 'created_at']) {
      if (new RegExp(`\\b${column}\\b`).test(grants[privilege])) {
        failures.push(`${table}: ${privilege} allowlist must not include system-owned column "${column}"`)
      }
    }
  }

  // 3. A residual table-level grant alongside column grants defeats the point.
  if (tableGrant && failures.length === 0) {
    failures.push(`${table}: a table-wide grant is still present, which overrides the column allowlist`)
  }
}

// 4. Ownership must be derived server-side, not merely excluded from the
//    allowlist, so legitimate inserts keep working without client-set owners.
for (const invariant of [
  /new\.business_id\s*:=\s*v_business_id/,
  /new\.author_id\s*:=\s*v_staff_id/,
  /security\s+definer/i,
]) {
  if (!invariant.test(stripComments(sql))) {
    failures.push('insert ownership must be derived server-side from the session (business_id/author_id)')
    break
  }
}

// 5. The view counter needs a single server-side writer.
if (!/record_announcement_view/.test(sql)) {
  failures.push('view_count must have a server-side writer (record_announcement_view)')
}
if (!/get_current_staff\(\)/.test(sql)) {
  failures.push('the view counter writer must verify membership via get_current_staff()')
}

// 6. High-risk form writes must use explicit payload allowlists and tenant filters.
const recruitment = readFileSync(join(root, 'src/pages/Recruitment.tsx'), 'utf8')
if (/\.update\(\s*formData\s*\)/.test(recruitment)) {
  failures.push('job_postings updates must not pass the whole formData object')
}
if (/\.insert\(\s*\{\s*\.\.\.formData/.test(recruitment)) {
  failures.push('job_postings inserts must not spread formData into the database payload')
}
if (!/\.eq\('business_id',\s*staff\.business_id\)/.test(recruitment)) {
  failures.push('job_postings updates must include the active business_id filter')
}

const maintenance = readFileSync(join(root, 'src/pages/MaintenanceRequests.tsx'), 'utf8')
if (/\.insert\(\s*\[\s*\{\s*\.\.\.formData/.test(maintenance)) {
  failures.push('maintenance_requests inserts must not spread formData into the database payload')
}
if (!/\.eq\('business_id',\s*staff\.business_id\)/.test(maintenance)) {
  failures.push('maintenance_requests status updates must include the active business_id filter')
}

if (failures.length) {
  console.error('Mass-assignment privilege closure is incomplete:')
  failures.forEach((failure) => console.error(`  - ${failure}`))
  process.exit(1)
}

const legacy = []
for (const relative of sourceFiles) {
  const text = readFileSync(join(root, relative), 'utf8')
  if (/\.update\(data\)/.test(text)) legacy.push(`${relative}: update(data)`)
  if (/\.insert\(\{\s*\.\.\.data[\s,]/s.test(text)) legacy.push(`${relative}: insert({...data})`)
}
if (legacy.length) {
  console.warn('Legacy mass-assignment call sites remain but are protected by the column allowlist:')
  legacy.forEach((item) => console.warn(`  - ${item}`))
}

console.log('Mass-assignment server-side privilege audit passed.')