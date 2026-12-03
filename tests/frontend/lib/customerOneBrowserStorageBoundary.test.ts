import { describe, expect, it } from 'vitest'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')

describe('customer onboarding browser-storage boundary', () => {
  it('does not persist invite tokens in localStorage', () => {
    const join = readFileSync(resolve(root, 'src/pages/Join.tsx'), 'utf8')
    expect(join).toContain('emailRedirectTo:')
    expect(join).toContain('/auth/callback?token=')
    expect(join).not.toMatch(/localStorage\\.(?:setItem|getItem|removeItem)\\s*\\(\\s*['"]avenize_pending_invite['"]/)
  })

  it('keeps OAuth onboarding context scoped to the current browser tab', () => {
    const onboarding = readFileSync(resolve(root, 'src/pages/Onboarding.tsx'), 'utf8')
    expect(onboarding).toContain("sessionStorage.getItem('avenize_oauth_pending')")
    expect(onboarding).toContain("sessionStorage.removeItem('avenize_oauth_pending')")
    expect(onboarding).not.toMatch(/localStorage\\.(?:setItem|getItem|removeItem)\\s*\\(\\s*['"]avenize_oauth_pending['"]/)
  })

  it('passes the repository browser-storage security audit', () => {
    execFileSync('node', ['scripts/security/audit-browser-storage.mjs'], {
      cwd: root,
      encoding: 'utf8',
      stdio: 'pipe',
    })
  })
})
