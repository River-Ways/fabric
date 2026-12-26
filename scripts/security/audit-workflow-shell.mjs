#!/usr/bin/env node
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const directory = '.github/workflows'
const files = readdirSync(directory).filter(file => /\.ya?ml$/i.test(file))
const failures = []
const patterns = [
  { label: 'curl piped to a shell', pattern: /\b(?:curl|wget)\b[^\n|]*\|\s*(?:sh|bash)\b/i },
  { label: 'PowerShell web response piped to expression execution', pattern: /\b(?:iwr|Invoke-WebRequest)\b[^\n|]*\|\s*(?:iex|Invoke-Expression)\b/i },
  { label: 'curl piped to PowerShell', pattern: /\bcurl\b[^\n|]*\|\s*(?:pwsh|powershell)\b/i },
]

for (const file of files) {
  const source = readFileSync(join(directory, file), 'utf8')
  const normalized = source.replace(/\\\r?\n/g, ' ')
  for (const { label, pattern } of patterns) {
    if (pattern.test(normalized)) failures.push(`${file}: ${label}`)
  }
}

if (failures.length) {
  console.error('Workflow shell audit failed:')
  for (const failure of failures) console.error(' - ' + failure)
  process.exit(1)
}
console.log(`Workflow shell audit passed (${files.length} workflow files checked).`)
