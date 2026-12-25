#!/usr/bin/env node
//
// Repository-wide mutation-surface inventory.
// This is deliberately a discovery report, not a vulnerability verdict: each
// callsite needs human review for authorization, schema validation, tenant
// derivation, and writable-field allowlisting.
//
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { extname } from 'node:path'

const extensions = new Set(['.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs'])
const tracked = execFileSync('git', ['ls-files', '-z', '--', 'src', 'supabase/functions'], { encoding: 'utf8' })
  .split('\0')
  .filter((file) => file && extensions.has(extname(file)))
  .sort()

if (!tracked.length) {
  console.error('Mutation inventory found no tracked application or Edge Function source files.')
  process.exit(1)
}

const findings = []
for (const file of tracked) {
  const source = readFileSync(file, 'utf8')
  const lines = source.split(/\r?\n/)
  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index]
    // Include chained calls split across nearby lines, but anchor each finding
    // at the .from() or .rpc() invocation so reviewers can navigate to it.
    if (/\.from\s*\(/.test(line)) {
      const window = lines.slice(index, Math.min(lines.length, index + 24)).join('\n')
      const tableMatch = line.match(/\.from\s*\(\s*(['"`])([^'"`]+)\1/)
      const table = tableMatch?.[2] ?? '<dynamic>'
      const actions = [...window.matchAll(/\.(insert|update|upsert|delete)\s*\(/g)]
        .map((match) => match[1])
      if (actions.length) {
        const uniqueActions = [...new Set(actions)]
        findings.push({
          file, line: index + 1, kind: 'table_mutation', table,
          actions: uniqueActions,
          review: 'verify authorization, strict input schema, tenant ownership, and writable-field allowlist',
        })
      }
    }
    const rpc = line.match(/\.rpc\s*\(\s*(['"`])([^'"`]+)\1/)
    if (rpc) findings.push({
      file, line: index + 1, kind: 'rpc_call', name: rpc[2],
      review: 'verify EXECUTE grants, caller identity, tenant scope, and argument validation',
    })
    const edge = line.match(/\.functions\.invoke\s*\(\s*(['"`])([^'"`]+)\1/)
    if (edge) findings.push({
      file, line: index + 1, kind: 'edge_function_call', name: edge[2],
      review: 'verify JWT policy, caller authorization, strict request schema, and tenant scope',
    })
  }
}

const unique = new Map()
for (const finding of findings) {
  const key = [finding.file, finding.line, finding.kind, finding.table ?? finding.name].join(':')
  if (!unique.has(key)) unique.set(key, finding)
}
const inventory = [...unique.values()]
const summary = inventory.reduce((result, item) => {
  result[item.kind] = (result[item.kind] ?? 0) + 1
  return result
}, {})
console.log(JSON.stringify({
  schema_version: 1,
  scope: 'tracked src/ and supabase/functions source files',
  source_files_scanned: tracked.length,
  callsites: inventory.length,
  summary,
  findings: inventory,
  interpretation: 'Discovery inventory only. Presence is not proof of a vulnerability or of missing controls.',
}, null, 2))
