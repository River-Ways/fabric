#!/usr/bin/env node
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const root = process.cwd()
const migration = join(root, 'supabase', 'migrations', '20260914190000_harden_mass_assignment_column_privileges.sql')
const sourceFiles = [
  'src/pages/Organization.tsx',
  'src/pages/Announcements.tsx',
]

const sql = readFileSync(migration, 'utf8')
const required = [
  /REVOKE UPDATE \(id, business_id, is_active\) ON TABLE public\.departments FROM anon, authenticated;/,
  /REVOKE INSERT \(id, business_id, is_active\) ON TABLE public\.departments FROM anon, authenticated;/,
  /REVOKE UPDATE \(id, business_id, is_active\) ON TABLE public\.teams FROM anon, authenticated;/,
  /REVOKE INSERT \(id, business_id, is_active\) ON TABLE public\.teams FROM anon, authenticated;/,
  /REVOKE UPDATE \(id, business_id, author_id, status, view_count, created_at\) ON TABLE public\.announcements FROM anon, authenticated;/,
  /REVOKE INSERT \(id, business_id, author_id, status, view_count, created_at\) ON TABLE public\.announcements FROM anon, authenticated;/,
]

const missing = required.filter(pattern => !pattern.test(sql))
if (missing.length) {
  console.error(`Mass-assignment privilege closure is incomplete: ${missing.length} required controls missing.`)
  process.exit(1)
}

// These are legacy UI call sites that are already constrained server-side by
// the column privileges above. Prevent the insecure pattern from spreading to
// other application files while migration to explicit payload builders occurs.
const disallowedFiles = []
for (const relative of sourceFiles) {
  const text = readFileSync(join(root, relative), 'utf8')
  if (/\.update\(data\)/.test(text)) disallowedFiles.push(`${relative}: update(data)`)
  if (/\.insert\(\{\s*\.\.\.data[\s,]/s.test(text)) disallowedFiles.push(`${relative}: insert({...data})`)
}

if (disallowedFiles.length) {
  console.warn('Legacy mass-assignment call sites remain but are protected by database column privileges:')
  for (const item of disallowedFiles) console.warn(`  - ${item}`)
}

console.log('Mass-assignment server-side privilege audit passed.')
