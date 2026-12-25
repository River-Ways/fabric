#!/usr/bin/env node
//
// Repository-wide mutation-surface inventory.
// AST-based discovery only: findings are not vulnerability verdicts.
// Each callsite needs review for authorization, validation, tenant derivation,
// and writable-field allowlisting.
//
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { extname } from 'node:path'
import { parseSync } from 'oxc-parser'

const extensions = new Set(['.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs'])
const tracked = execFileSync('git', ['ls-files', '-z', '--', 'src', 'supabase/functions'], { encoding: 'utf8' })
  .split('\0')
  .filter((file) => file && extensions.has(extname(file)))
  .sort()

if (!tracked.length) {
  console.error('Mutation inventory found no tracked application or Edge Function source files.')
  process.exit(1)
}

const MUTATIONS = new Set(['insert', 'update', 'upsert', 'delete'])
const findings = []

const memberName = (node) => {
  if (node?.type !== 'MemberExpression') return null
  if (!node.computed && node.property?.type === 'Identifier') return node.property.name
  if (node.computed && ['Literal', 'StringLiteral'].includes(node.property?.type)) return node.property.value
  return null
}

function unwrap(node) {
  let current = node
  while (current && ['ChainExpression', 'TSAsExpression', 'TSNonNullExpression', 'ParenthesizedExpression', 'TSInstantiationExpression'].includes(current.type)) {
    current = current.expression
  }
  return current
}

function findFromCall(node) {
  let current = unwrap(node)
  while (current) {
    if (current.type === 'CallExpression' && memberName(current.callee) === 'from') return current
    if (current.type === 'CallExpression' && current.callee?.type === 'MemberExpression') {
      current = unwrap(current.callee.object)
      continue
    }
    if (current.type === 'MemberExpression') {
      current = unwrap(current.object)
      continue
    }
    break
  }
  return null
}

function literalName(node) {
  const value = unwrap(node)
  if (value?.type === 'Literal' || value?.type === 'StringLiteral') {
    return typeof value.value === 'string' ? value.value : null
  }
  if (value?.type === 'TemplateLiteral' && value.expressions?.length === 0) {
    return value.quasis?.[0]?.value?.cooked ?? null
  }
  return null
}

function collectCalls(node, visit) {
  if (!node || typeof node !== 'object') return
  if (Array.isArray(node)) {
    for (const child of node) collectCalls(child, visit)
    return
  }
  if (node.type === 'CallExpression') visit(node)
  for (const [key, value] of Object.entries(node)) {
    if (key === 'type' || key === 'start' || key === 'end') continue
    if (Array.isArray(value)) collectCalls(value, visit)
    else if (value && typeof value === 'object' && typeof value.type === 'string') collectCalls(value, visit)
  }
}

for (const file of tracked) {
  const source = readFileSync(file, 'utf8')
  const parsed = parseSync(file, source)
  if (parsed.errors?.length) {
    console.error(`Mutation inventory could not parse ${file}: ${parsed.errors[0].message}`)
    process.exit(1)
  }

  collectCalls(parsed.program, (call) => {
    const method = memberName(call.callee)
    const line = source.slice(0, call.start).split('\n').length

    if (MUTATIONS.has(method)) {
      const fromCall = findFromCall(call.callee?.object)
      if (!fromCall) return
      const table = literalName(fromCall.arguments?.[0]) ?? '<dynamic>'
      const fromOwner = fromCall.callee?.object
      const isStorage = memberName(fromOwner) === 'storage'
      findings.push({
        file, line,
        kind: isStorage ? 'storage_mutation' : 'table_mutation',
        table,
        action: method,
        review: isStorage
          ? 'verify bucket policy, object ownership, content validation, and signed-URL scope'
          : 'verify authorization, strict input schema, tenant ownership, and writable-field allowlist',
      })
      return
    }

    if (method === 'rpc') {
      findings.push({
        file, line, kind: 'rpc_call',
        name: literalName(call.arguments?.[0]) ?? '<dynamic>',
        review: 'verify EXECUTE grants, caller identity, tenant scope, and argument validation',
      })
      return
    }

    if (method === 'invoke' && memberName(call.callee?.object) === 'functions') {
      findings.push({
        file, line, kind: 'edge_function_call',
        name: literalName(call.arguments?.[0]) ?? '<dynamic>',
        review: 'verify JWT policy, caller authorization, strict request schema, and tenant scope',
      })
    }
  })
}

const unique = new Map()
for (const finding of findings) {
  const key = [finding.file, finding.line, finding.kind, finding.table ?? finding.name, finding.action ?? ''].join(':')
  if (!unique.has(key)) unique.set(key, finding)
}
const inventory = [...unique.values()].sort((a, b) => a.file.localeCompare(b.file) || a.line - b.line)
const summary = inventory.reduce((result, item) => {
  result[item.kind] = (result[item.kind] ?? 0) + 1
  return result
}, {})
if (!inventory.length) {
  console.error('Mutation inventory found zero callsites; refusing to treat an empty scan as evidence.')
  process.exit(1)
}
console.log(JSON.stringify({
  schema_version: 2,
  scope: 'tracked src/ and supabase/functions source files',
  parser: 'oxc-parser AST',
  source_files_scanned: tracked.length,
  callsites: inventory.length,
  summary,
  findings: inventory,
  interpretation: 'Discovery inventory only. Presence is not proof of a vulnerability or of missing controls.',
}, null, 2))
