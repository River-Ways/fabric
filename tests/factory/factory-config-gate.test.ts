import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { afterEach, describe, expect, it } from 'vitest'
import { evaluateFactoryContract } from '../../scripts/factory-config-gate.mjs'

const roots: string[] = []
const fixture = () => {
  const root = mkdtempSync(join(tmpdir(), 'avenize-factory-'))
  roots.push(root)
  const files: Record<string, string> = {
    'paperclip/README.md': 'https://github.com/River-Ways/fabric',
    'paperclip/COMPANY.md': 'name: Avenize',
    'paperclip/FACTORY_OPERATING_CONTRACT.md': [
      'GitHub Issues', 'GitHub Pull Requests', 'Do not introduce another task queue',
      'existing Avenize agent-company roles', 'Do not create parallel or duplicate agent roles',
      'Human approval required', 'Production deployments', 'Database migrations',
      'Secrets, credentials, billing, payments', 'autonomous worker pool is NOT ACTIVE',
      'does not itself provision an agent runtime', 'SOURCE-CONFIRMED', 'TEST-CONFIRMED',
      'BLOCKED', 'NOT RUN',
    ].join('\n'),
    '.agents/AGENT_ENGINEERING_HARNESS.md': 'AI output is never proof of success',
    'docs/operations/AI_DEV_OPERATING_SYSTEM.md': 'Continuous closure loop\ninspect -> classify -> fix -> test -> verify -> release -> re-scan',
    'docs/SARAH_FABLE_ORCHESTRATION_CONSTITUTION.md': 'No unbounded agent loops\nA failed node must stop dependent nodes',
    'src/lib/avenizeCapabilityRegistry.ts': "id: 'ai-workforce'\nid: 'business-memory'\nid: 'agent-harness'",
    'scripts/agent-harness-gate.mjs': 'harness',
    'scripts/avenize_control_plane.py': 'control plane',
  }
  for (const [path, content] of Object.entries(files)) {
    const target = join(root, path)
    mkdirSync(join(target, '..'), { recursive: true })
    writeFileSync(target, content)
  }
  return root
}

afterEach(() => {
  for (const root of roots.splice(0)) rmSync(root, { recursive: true, force: true })
})

describe('Avenize software factory contract', () => {
  it('accepts the canonical repository and existing governed foundations', () => {
    const report = evaluateFactoryContract(fixture())
    expect(report.verdict).toBe('PASS')
    expect(report.summary.failed).toBe(0)
  })

  it('fails closed when the Paperclip repository pointer is stale', () => {
    const root = fixture()
    writeFileSync(join(root, 'paperclip/README.md'), 'https://github.com/akinsify00511-cpu/fabric')
    const report = evaluateFactoryContract(root)
    expect(report.verdict).toBe('FAIL')
    expect(report.failures.map(failure => failure.id)).toContain('repository:canonical')
  })

  it('fails closed when production approval boundaries are removed', () => {
    const root = fixture()
    const path = join(root, 'paperclip/FACTORY_OPERATING_CONTRACT.md')
    writeFileSync(path, 'GitHub Issues\nGitHub Pull Requests\n')
    const report = evaluateFactoryContract(root)
    expect(report.verdict).toBe('FAIL')
    expect(report.failures.map(failure => failure.id)).toContain('safety:human-approval')
  })
})
