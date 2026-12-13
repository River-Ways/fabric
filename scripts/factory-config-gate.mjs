#!/usr/bin/env node
import { existsSync, readFileSync, mkdirSync, writeFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

export function evaluateFactoryContract(root = process.cwd()) {
  const checks = []
  const failures = []
  const read = path => {
    const absolute = resolve(root, path)
    return existsSync(absolute) ? readFileSync(absolute, 'utf8') : null
  }
  const check = (id, ok, detail) => {
    checks.push({ id, status: ok ? 'PASS' : 'FAIL', detail })
    if (!ok) failures.push({ id, detail })
  }

  const required = [
    'paperclip/README.md',
    'paperclip/COMPANY.md',
    'paperclip/FACTORY_OPERATING_CONTRACT.md',
    '.agents/AGENT_ENGINEERING_HARNESS.md',
    'docs/operations/AI_DEV_OPERATING_SYSTEM.md',
    'docs/SARAH_FABLE_ORCHESTRATION_CONSTITUTION.md',
    'src/lib/avenizeCapabilityRegistry.ts',
    'scripts/agent-harness-gate.mjs',
    'scripts/avenize_control_plane.py',
  ]
  for (const path of required) {
    check(`file:${path}`, !!read(path), 'required existing factory component is present')
  }

  const readme = read('paperclip/README.md') || ''
  const contract = read('paperclip/FACTORY_OPERATING_CONTRACT.md') || ''
  const harness = read('.agents/AGENT_ENGINEERING_HARNESS.md') || ''
  const operatingSystem = read('docs/operations/AI_DEV_OPERATING_SYSTEM.md') || ''
  const sarah = read('docs/SARAH_FABLE_ORCHESTRATION_CONSTITUTION.md') || ''
  const registry = read('src/lib/avenizeCapabilityRegistry.ts') || ''

  check('company:identity', /name: Avenize/.test(read('paperclip/COMPANY.md') || ''), 'Paperclip company manifest identifies Avenize')
  check(
    'repository:canonical',
    readme.includes('https://github.com/River-Ways/fabric') &&
      !readme.includes('https://github.com/akinsify00511-cpu/fabric'),
    'Paperclip points to the current canonical Avenize repository, not the retired owner path',
  )
  check(
    'queue:single-source',
    /GitHub Issues/.test(contract) && /GitHub Pull Requests/.test(contract) &&
      /Do not introduce another task queue/.test(contract),
    'engineering issues and pull requests remain the canonical work queue and implementation record',
  )
  check(
    'roles:reuse-existing',
    /existing Avenize agent-company roles/.test(contract) &&
      /Do not create parallel or duplicate agent roles/.test(contract),
    'factory reuses the existing agent-company role model',
  )
  check(
    'safety:human-approval',
    /Human approval required/.test(contract) &&
      /Production deployments/.test(contract) &&
      /Database migrations/.test(contract) &&
      /Secrets, credentials, billing, payments/.test(contract),
    'sensitive production, data, identity, and financial actions remain approval-gated',
  )
  check(
    'runtime:no-false-claim',
    /autonomous worker pool is NOT ACTIVE/.test(contract) &&
      /does not itself provision an agent runtime/.test(contract),
    'repository configuration is not misrepresented as an active autonomous runtime',
  )
  check(
    'evidence:truthful-status',
    ['SOURCE-CONFIRMED', 'TEST-CONFIRMED', 'BLOCKED', 'NOT RUN'].every(term => contract.includes(term)) &&
      harness.includes('AI output is never proof of success'),
    'factory requires evidence classes and prohibits unsupported success claims',
  )
  check(
    'orchestration:bounded',
    /No unbounded agent loops/.test(sarah) &&
      /A failed node must stop dependent nodes/.test(sarah),
    'agent plans are finite and dependent work stops on failed prerequisites',
  )
  check(
    'capabilities:existing',
    ["id: 'ai-workforce'", "id: 'business-memory'", "id: 'agent-harness'"].every(term => registry.includes(term)),
    'factory reuses registered Avenize workforce, memory, and harness capabilities',
  )
  check(
    'continuous-loop:existing',
    /Continuous closure loop/.test(operatingSystem) &&
      /inspect -> classify -> fix -> test -> verify -> release -> re-scan/.test(operatingSystem),
    'factory extends the existing continuous engineering loop',
  )

  return {
    schema: 'avenize.software-factory-contract.v1',
    verdict: failures.length ? 'FAIL' : 'PASS',
    checks,
    failures,
    summary: { total: checks.length, passed: checks.length - failures.length, failed: failures.length },
  }
}

function main() {
  const report = {
    ...evaluateFactoryContract(),
    generated_at: new Date().toISOString(),
  }
  console.log(JSON.stringify(report, null, 2))
  const output = process.env.FACTORY_EVIDENCE_FILE
  if (output) {
    const target = resolve(process.cwd(), output)
    mkdirSync(dirname(target), { recursive: true })
    writeFileSync(target, JSON.stringify(report, null, 2) + '\n')
  }
  if (report.verdict !== 'PASS') process.exit(1)
}

const invokedPath = process.argv[1] ? resolve(process.argv[1]) : ''
if (invokedPath && invokedPath === resolve(fileURLToPath(import.meta.url))) main()
