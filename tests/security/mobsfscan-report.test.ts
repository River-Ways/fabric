import { afterEach, describe, expect, it } from 'vitest'
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { resolve } from 'node:path'
import { spawnSync } from 'node:child_process'

const dirs: string[] = []
function runReport(results: Record<string, unknown>) {
  const dir = mkdtempSync(resolve(tmpdir(), 'mobsfscan-gate-'))
  dirs.push(dir)
  const report = resolve(dir, 'report.json')
  writeFileSync(report, JSON.stringify({ results }))
  return spawnSync(process.execPath, [
    'scripts/security/check-mobsfscan-report.mjs',
    report,
  ], { encoding: 'utf8' })
}

afterEach(() => {
  for (const dir of dirs.splice(0)) rmSync(dir, { recursive: true, force: true })
})

describe('MobSFscan risk gate', () => {
  it('retains informational and reviewed low-risk warnings without failing', () => {
    const result = runReport({
      android_root_detection: { metadata: { severity: 'INFO' } },
      js_client_side_auth_gate: { metadata: { severity: 'WARNING', cvss: 0 } },
    })
    expect(result.status).toBe(0)
    expect(result.stdout).toContain('warnings/mitigations retained: 1')
  })

  it('blocks ERROR findings even when CVSS is absent', () => {
    const result = runReport({ android_insecure_exported_component: { metadata: { severity: 'ERROR' } } })
    expect(result.status).toBe(1)
    expect(result.stderr).toContain('android_insecure_exported_component')
  })

  it('accepts task-hijacking findings only when Android mitigations are present', () => {
    const result = runReport({ android_task_hijacking1: { metadata: { severity: 'ERROR' } } })
    expect(result.status).toBe(0)
    expect(result.stdout).toContain('Android target SDK: 36')
    expect(result.stderr).toContain('MITIGATED')
  })

  it('blocks high CVSS findings regardless of warning label', () => {
    const result = runReport({ insecure_storage: { metadata: { severity: 'WARNING', cvss: 8.1 } } })
    expect(result.status).toBe(1)
  })
})
