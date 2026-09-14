#!/usr/bin/env node
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const root = '.github/workflows'
const findings = []

for (const file of readdirSync(root).filter(name => /\.(yml|yaml)$/.test(name))) {
  const path = join(root, file)
  const text = readFileSync(path, 'utf8')
  const hasPullRequestTrigger = /(^|\n)\s*pull_request\s*:/.test(text)
  if (!hasPullRequestTrigger) continue

  if (/contents:\s*write/.test(text)) {
    findings.push(`${path}: pull_request workflow requests contents: write`)
  }

  if (/\bgit\s+push\b/.test(text)) {
    findings.push(`${path}: pull_request workflow can execute git push`)
  }

  if (/uses:\s*actions\/checkout@[^\n]+\n(?:.|\n)*?persist-credentials:\s*true/.test(text)) {
    findings.push(`${path}: pull_request workflow leaves checkout credentials persisted`)
  }
}

if (findings.length) {
  console.error('SECURITY: unsafe pull-request workflow capabilities detected:')
  for (const finding of findings) console.error(`- ${finding}`)
  process.exit(1)
}

console.log('SECURITY: pull-request workflow safety audit passed.')
