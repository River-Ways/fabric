#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const migrations = execFileSync('git', ['ls-files', '--', 'supabase/migrations'], { encoding: 'utf8' })
  .split(/\r?\n/).filter(Boolean).sort()

const buckets = new Map()
const policies = []

for (const file of migrations) {
  const text = readFileSync(file, 'utf8')
  const bucketMatches = text.matchAll(/(?:INSERT INTO|UPDATE)\s+storage\.buckets[\s\S]{0,300}?(?:'([a-z0-9_-]+)'|id\s*=\s*'([a-z0-9_-]+)')[\s\S]{0,120}?public\s*=\s*(TRUE|FALSE)/gi)
  for (const match of bucketMatches) {
    const id = match[1] || match[2]
    buckets.set(id, match[3].toUpperCase() === 'TRUE')
  }

  // UPDATE statements commonly put SET before WHERE, so explicitly resolve
  // the known private documents bucket regardless of clause ordering.
  if (/UPDATE\s+storage\.buckets[\s\S]{0,200}SET\s+public\s*=\s*FALSE[\s\S]{0,200}WHERE\s+id\s*=\s*'documents'/i.test(text)) {
    buckets.set('documents', false)
  }

  const policyRegex = /CREATE POLICY\s+"([^"]+)"\s+ON\s+storage\.objects\s+FOR\s+(SELECT|INSERT|UPDATE|DELETE)[\s\S]{0,1400}?/gi
  for (const match of text.matchAll(policyRegex)) {
    const start = match.index ?? 0
    const fragment = text.slice(start, start + 1800)
    policies.push({ file, name: match[1], command: match[2], fragment })
  }
}

const findings = []
const intentionallyPublic = new Set(['avatars', 'brand-assets'])

for (const [bucket, isPublic] of buckets) {
  if (isPublic && !intentionallyPublic.has(bucket)) {
    findings.push(`${bucket} storage bucket is public without an explicit public-asset allowlist entry`)
  }
}

if (buckets.get('documents') !== false) {
  findings.push('documents storage bucket must resolve to public = FALSE')
}

const documentPolicies = policies.filter((policy) => /documents/i.test(policy.name + policy.fragment))
for (const policy of documentPolicies) {
  if (/TO\s+(anon|public)/i.test(policy.fragment)) {
    findings.push(`${policy.file}: documents storage policy ${policy.name} grants anonymous/public access`)
  }
  if (/USING\s*\(\s*bucket_id\s*=\s*'documents'\s*\)/i.test(policy.fragment) || /WITH CHECK\s*\(\s*bucket_id\s*=\s*'documents'\s*\)/i.test(policy.fragment)) {
    findings.push(`${policy.file}: documents storage policy ${policy.name} lacks tenant-bound object-path authorization`)
  }
}

const insertPolicy = documentPolicies.find((policy) => policy.command === 'INSERT' && /documents_business_insert/i.test(policy.name))
const updatePolicy = documentPolicies.find((policy) => policy.command === 'UPDATE' && /documents_business_update/i.test(policy.name))
for (const [label, policy] of [['insert', insertPolicy], ['update', updatePolicy]]) {
  if (!policy) {
    findings.push(`documents ${label} policy is missing`)
    continue
  }
  if (!/split_part\(name,\s*'\\/',\s*1\)\s+IN\s*\(/i.test(policy.fragment)) findings.push(`documents ${label} policy is not tenant-path bound`)
  if (!/metadata->>'mimetype'/i.test(policy.fragment)) findings.push(`documents ${label} policy lacks MIME allowlist`)
  if (!/metadata->>'size'/i.test(policy.fragment) || !/26214400/.test(policy.fragment)) findings.push(`documents ${label} policy lacks 25 MiB size bound`)
}

if (findings.length) {
  console.error('SECURITY: storage policy audit failed:')
  for (const finding of findings) console.error(`- ${finding}`)
  process.exit(1)
}

console.log('SECURITY: storage policy audit passed — sensitive buckets are private by default and company documents are tenant-bound and size/type constrained.')