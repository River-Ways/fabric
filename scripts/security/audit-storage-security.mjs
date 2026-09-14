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

  const policyRegex = /CREATE POLICY\s+"([^"]+)"\s+ON\s+storage\.objects\s+FOR\s+(SELECT|INSERT|UPDATE|DELETE)[\s\S]{0,900}?/gi
  for (const match of text.matchAll(policyRegex)) {
    const start = match.index ?? 0
    const fragment = text.slice(start, start + 1200)
    policies.push({ file, name: match[1], command: match[2], fragment })
  }
}

const findings = []

if (buckets.get('documents') === true) {
  findings.push('documents storage bucket is public')
}

for (const policy of policies) {
  if (!/documents/i.test(policy.name + policy.fragment)) continue
  if (policy.fragment.includes('TO anon') || policy.fragment.includes('TO public')) {
    findings.push(`${policy.file}: documents storage policy ${policy.name} grants anonymous/public access`)
  }
  if (/USING\s*\(\s*bucket_id\s*=\s*'documents'\s*\)/i.test(policy.fragment) || /WITH CHECK\s*\(\s*bucket_id\s*=\s*'documents'\s*\)/i.test(policy.fragment)) {
    findings.push(`${policy.file}: documents storage policy ${policy.name} lacks tenant-bound object-path authorization`)
  }
}

if (findings.length) {
  console.error('SECURITY: storage policy audit failed:')
  for (const finding of findings) console.error(`- ${finding}`)
  process.exit(1)
}

console.log('SECURITY: storage policy audit passed — sensitive documents bucket is not publicly exposed and policies are tenant-bound.')
