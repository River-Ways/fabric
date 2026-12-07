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
    expect(join).not.toMatch(/localStorage\.(?:setItem|getItem|removeItem)\s*\(\s*['"]avenize_pending_invite['"]/)
  })

  // The callback consumes this non-secret internal destination once; it is
  // tab-scoped and must never be promoted to persistent localStorage.
  it('keeps the post-login destination in tab-scoped storage', () => {
    const loginRedirect = readFileSync(resolve(root, 'src/lib/loginRedirect.ts'), 'utf8')
    expect(loginRedirect).toContain("const PENDING_REDIRECT_KEY = 'avenize_post_login_redirect'")
    expect(loginRedirect).toContain('window.sessionStorage')
    expect(loginRedirect).not.toMatch(/localStorage\.(?:setItem|getItem|removeItem)\s*\(\s*['"]avenize_post_login_redirect['"]/)
  })

  it('passes the repository browser-storage security audit', () => {
    execFileSync('node', ['scripts/security/audit-browser-storage.mjs'], {
      cwd: root,
      encoding: 'utf8',
      stdio: 'pipe',
    })
  })
})
