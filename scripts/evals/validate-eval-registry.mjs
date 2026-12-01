#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { access } from 'node:fs/promises'

const registryPath = new URL('./registry.json', import.meta.url)
const registry = JSON.parse(await readFile(registryPath, 'utf8'))
const pkg = JSON.parse(await readFile(new URL('../../package.json', import.meta.url), 'utf8'))
const failures = []
const ids = new Set()
const domains = new Set(['functional', 'security', 'ai', 'performance', 'experience', 'integration', 'release'])
const statuses = new Set(['defined', 'execution-evidence-required', 'live-execution-required'])

function fail(message) { failures.push(message) }
async function exists(path) {
  try { await access(new URL('../../' + path, import.meta.url)); return true } catch { return false }
}

if (registry.schema !== 'avenize.eval-registry.v1') fail('Unsupported evaluation registry schema')
if (!Array.isArray(registry.evaluations) || registry.evaluations.length === 0) fail('Registry must contain at least one evaluation')
for (const evaluation of registry.evaluations ?? []) {
  if (!evaluation.id || ids.has(evaluation.id)) fail('Missing or duplicate evaluation id: ' + (evaluation.id ?? '(empty)'))
  ids.add(evaluation.id)
  if (!domains.has(evaluation.domain)) fail(evaluation.id + ': unsupported domain ' + evaluation.domain)
  if (!evaluation.name?.trim()) fail(evaluation.id + ': missing name')
  if (!statuses.has(evaluation.status)) fail(evaluation.id + ': invalid status ' + evaluation.status)
  if (!Array.isArray(evaluation.evidence) || evaluation.evidence.length === 0) fail(evaluation.id + ': evidence requirements are mandatory')

  const verification = evaluation.verification ?? {}
  if (verification.kind === 'script' && !pkg.scripts?.[verification.name]) {
    fail(evaluation.id + ': package script not found: ' + verification.name)
  } else if (verification.kind === 'workflow') {
    if (!await exists('.github/workflows/' + verification.name + '.yml')) fail(evaluation.id + ': workflow not found: ' + verification.name)
  } else if (verification.kind === 'workflow_job') {
    const workflowPath = '.github/workflows/' + verification.workflow + '.yml'
    if (!await exists(workflowPath)) {
      fail(evaluation.id + ': workflow not found: ' + verification.workflow)
    } else {
      const workflow = await readFile(new URL('../../' + workflowPath, import.meta.url), 'utf8')
      if (!workflow.split('\n').includes('  ' + verification.job + ':')) fail(evaluation.id + ': workflow job not found: ' + verification.job)
    }
  } else if (verification.kind === 'file') {
    if (!await exists(verification.path)) fail(evaluation.id + ': evidence target not found: ' + verification.path)
  } else if (!['script', 'workflow', 'workflow_job', 'file'].includes(verification.kind)) {
    fail(evaluation.id + ': unsupported verification kind: ' + verification.kind)
  }
}

const result = {
  schema: 'avenize.eval-registry-validation.v1',
  verdict: failures.length ? 'FAIL' : 'PASS',
  evaluation_count: registry.evaluations?.length ?? 0,
  domain_coverage: [...new Set((registry.evaluations ?? []).map(item => item.domain))].sort(),
  failures,
  note: 'Registry validation proves inventory integrity only. It does not execute evaluations or certify product quality.'
}
console.log(JSON.stringify(result, null, 2))
if (failures.length) process.exit(1)
