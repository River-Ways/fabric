import { afterEach, beforeEach, describe, expect, it } from 'vitest'
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join, resolve } from 'node:path'
import { execFileSync, spawnSync } from 'node:child_process'

describe('browser storage security audit', () => {
  let root: string
  const auditSource = resolve(process.cwd(), 'scripts/security/audit-browser-storage.mjs')

  beforeEach(() => {
    root = mkdtempSync(join(tmpdir(), 'avenize-storage-audit-'))
    execFileSync('git', ['init', '--quiet'], { cwd: root })
    execFileSync('git', ['config', 'user.email', 'audit-fixture@example.invalid'], { cwd: root })
    execFileSync('git', ['config', 'user.name', 'Audit Fixture'], { cwd: root })
    mkdirSync(join(root, 'scripts/security'), { recursive: true })
    copyFileSync(auditSource, join(root, 'scripts/security/audit-browser-storage.mjs'))
  })

  afterEach(() => {
    rmSync(root, { recursive: true, force: true })
  })

  function fixture(path: string, source: string) {
    const target = join(root, path)
    mkdirSync(dirname(target), { recursive: true })
    writeFileSync(target, source)
  }

  function runAudit() {
    execFileSync('git', ['add', 'src', 'scripts'], { cwd: root })
    return spawnSync(process.execPath, ['scripts/security/audit-browser-storage.mjs'], {
      cwd: root,
      encoding: 'utf8',
    })
  }

  it('allows only the consent preference key in the two consent modules', () => {
    fixture('src/components/CookieConsent.tsx', [
      "const stored = localStorage.getItem('cookie_consent')",
      "localStorage.setItem('cookie_consent', JSON.stringify({ analytics: true, marketing: false }))",
    ].join('\n'))
    fixture('src/lib/metaPixel.ts', "const raw = window.localStorage.getItem('cookie_consent')")
    const result = runAudit()
    expect(result.status).toBe(0)
    expect(result.stdout).toContain('browser-storage audit passed')
  })

  it('does not let a consent read hide another sensitive storage write on the same line', () => {
    fixture('src/components/CookieConsent.tsx',
      "const stored = localStorage.getItem('cookie_consent'); localStorage.setItem('access_token', token)")
    const result = runAudit()
    expect(result.status).not.toBe(0)
    expect(result.stderr).toContain('sensitive browser-storage key/pattern')
  })

  it('rejects persisted PII and legacy invitation state', () => {
    fixture('src/pages/Signup.tsx', [
      "localStorage.setItem('user_email', email)",
      "localStorage.setItem('avenize_pending_invite', inviteToken)",
    ].join('\n'))
    const result = runAudit()
    expect(result.status).not.toBe(0)
    expect(result.stderr).toContain('likely PII persisted in localStorage')
    expect(result.stderr).toContain('legacy onboarding/invite state must not use localStorage')
  })
})
