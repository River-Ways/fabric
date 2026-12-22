import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { render, screen } from '@testing-library/react'
import DeploymentNotConfigured from '../../../src/components/DeploymentNotConfigured'
import { isSupabaseConfigured } from '../../../src/lib/supabase'

const ROOT = process.cwd()
const read = (p: string) => readFileSync(join(ROOT, 'src', 'pages', p), 'utf-8')

/**
 * A production build without VITE_SUPABASE_URL still renders a complete sign-in
 * form; it just cannot reach a database. The failure then reads as "wrong
 * password", which is the most expensive kind of wrong: it blames the user.
 *
 * Live production was serving exactly that bundle (verified 2026-12-22 — the
 * artifact contained placeholder.supabase.co and the console reported the
 * missing variables). This test keeps the honest surface in place.
 */
describe('an unconfigured deployment says so', () => {
  it('is unconfigured in this test environment, which is the case under test', () => {
    expect(isSupabaseConfigured).toBe(false)
  })

  it('renders an alert naming the missing variables', () => {
    render(<DeploymentNotConfigured surface="Sign in" />)
    const alert = screen.getByRole('alert')
    expect(alert).toBeTruthy()
    expect(alert.textContent).toContain('not connected to its backend')
    expect(alert.textContent).toContain('VITE_SUPABASE_URL')
    expect(alert.textContent).toContain('VITE_SUPABASE_ANON_KEY')
    // It must not imply the user's password is wrong.
    expect(alert.textContent).toContain('no password is being rejected')
  })

  it('every auth surface renders it', () => {
    for (const page of ['Login.tsx', 'Signup.tsx']) {
      const src = read(page)
      expect(src, `${page} does not render the notice`).toContain('<DeploymentNotConfigured surface=')
    }
  })

  it('the sign-in and sign-up handlers refuse before attempting a request', () => {
    for (const page of ['Login.tsx', 'Signup.tsx']) {
      const src = read(page)
      expect(src, `${page} does not guard on isSupabaseConfigured`).toContain('if (!isSupabaseConfigured)')
      // The guard must precede the network call in the same handler.
      const guard = src.indexOf('if (!isSupabaseConfigured)')
      const call = src.indexOf('supabase.auth.signIn', guard)
      const signUp = src.indexOf('supabase.auth.signUp', guard)
      const next = call === -1 ? signUp : call
      expect(next, `${page} calls the backend before the configuration guard`).toBeGreaterThan(guard)
    }
  })
})
