#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations'], { encoding: 'utf8' }).split(/\r?\n/).filter(Boolean).sort()
const buckets = new Map(), policies = new Map()
for (const file of migrations) {
  const text = readFileSync(file, 'utf8')
  for (const match of text.matchAll(/(?:INSERT INTO|UPDATE)\s+storage\.buckets[\s\S]{0,300}?(?:'([a-zA-Z0-9_-]+)'|id\s*=\s*'([a-zA-Z0-9_-]+)')[\s\S]{0,120}?public\s*=\s*(TRUE|FALSE)/gi)) buckets.set(match[1] || match[2], match[3].toUpperCase() === 'TRUE')
  for (const match of text.matchAll(/UPDATE\s+storage\.buckets\s+SET\s+public\s*=\s*(TRUE|FALSE)[\s\S]{0,240}?WHERE\s+id\s*=\s*'([a-zA-Z0-9_-]+)'/gi)) buckets.set(match[2], match[1].toUpperCase() === 'TRUE')
  for (const match of text.matchAll(/UPDATE\s+storage\.buckets\s+SET\s+public\s*=\s*(TRUE|FALSE)[\s\S]{0,240}?WHERE\s+id\s+IN\s*\(([^)]*)\)/gi)) for (const id of match[2].matchAll(/'([a-zA-Z0-9_-]+)'/g)) buckets.set(id[1], match[1].toUpperCase() === 'TRUE')
  if (/UPDATE\s+storage\.buckets[\s\S]{0,200}SET\s+public\s*=\s*FALSE[\s\S]{0,200}WHERE\s+id\s*=\s*'documents'/i.test(text)) buckets.set('documents', false)
  for (const match of text.matchAll(/DROP POLICY IF EXISTS\s+"([^"]+)"\s+ON\s+storage\.objects/gi)) policies.delete(match[1])
  for (const match of text.matchAll(/CREATE POLICY\s+"([^"]+)"\s+ON\s+storage\.objects\s+FOR\s+(SELECT|INSERT|UPDATE|DELETE)[\s\S]{0,1400}?/gi)) { const start = match.index ?? 0; policies.set(match[1], { file, name: match[1], command: match[2], fragment: text.slice(start, start + 1800) }) }
}
const findings = [], intentionallyPublic = new Set(['avatars','brand-assets'])
for (const [bucket,isPublic] of buckets) if (isPublic && !intentionallyPublic.has(bucket)) findings.push(`${bucket} storage bucket is public without an explicit public-asset allowlist entry`)
if (buckets.get('documents') !== false) findings.push('documents storage bucket must resolve to public = FALSE')
for (const policy of [...policies.values()].filter(p => /documents/i.test(p.name + p.fragment))) {
  if (/TO\s+(anon|public)/i.test(policy.fragment)) findings.push(`${policy.file}: documents storage policy ${policy.name} grants anonymous/public access`)
  if (/USING\s*\(\s*bucket_id\s*=\s*'documents'\s*\)/i.test(policy.fragment) || /WITH CHECK\s*\(\s*bucket_id\s*=\s*'documents'\s*\)/i.test(policy.fragment)) findings.push(`${policy.file}: documents storage policy ${policy.name} lacks tenant-bound object-path authorization`)
}
for (const [label,policy] of [['insert',[...policies.values()].find(p => p.command==='INSERT' && /documents_business_insert/i.test(p.name))],['update',[...policies.values()].find(p => p.command==='UPDATE' && /documents_business_update/i.test(p.name))]]) {
  if (!policy) { findings.push(`documents ${label} policy is missing`); continue }
  if (!/split_part\(name,\s*'\/',\s*1\)\s+IN\s*\(/i.test(policy.fragment)) findings.push(`documents ${label} policy is not tenant-path bound`)
  if (!/metadata->>'mimetype'/i.test(policy.fragment)) findings.push(`documents ${label} policy lacks MIME allowlist`)
  if (!/metadata->>'size'/i.test(policy.fragment) || !/26214400/.test(policy.fragment)) findings.push(`documents ${label} policy lacks 25 MiB size bound`)
}
if (findings.length) { console.error('SECURITY: storage policy audit failed:'); findings.forEach(f=>console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: storage policy audit passed — sensitive buckets are private by default and company documents are tenant-bound and size/type constrained.')
