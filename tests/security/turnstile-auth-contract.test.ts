import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('Supabase Auth Turnstile integration contract', () => {
  const signup = readFileSync('src/pages/Signup.tsx', 'utf8')
  const login = readFileSync('src/pages/Login.tsx', 'utf8')
  const recovery = readFileSync('src/pages/ForgotPassword.tsx', 'utf8')
  const widget = readFileSync('src/components/TurnstileWidget.tsx', 'utf8')
  const worker = readFileSync('cloudflare/worker.ts', 'utf8')
  const envExample = readFileSync('.env.example', 'utf8')

  it.each([
    ['sign-up', signup, 'supabase.auth.signUp'],
    ['password sign-in', login, 'supabase.auth.signInWithPassword'],
    ['password recovery', recovery, 'supabase.auth.resetPasswordForEmail'],
  ])('renders a challenge and forwards the token for %s', (_name, source, authMethod) => {
    expect(source).toContain(authMethod)
    expect(source).toContain('TurnstileWidget')
    expect(source).toContain('captchaToken: captchaToken ?? undefined')
    expect(source).toContain('isTurnstileConfigured && !captchaToken')
    expect(source).toContain('setCaptchaResetSignal((value) => value + 1)')
  })

  it('loads the explicit Cloudflare widget and clears expired or failed tokens', () => {
    expect(widget).toContain('https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit')
    expect(widget).toContain("'expired-callback'")
    expect(widget).toContain("'error-callback'")
    expect(widget).toContain('window.turnstile.reset')
    expect(widget).toContain('window.turnstile.remove')
  })

  it('allows only the Turnstile resources needed by the challenge in the Worker CSP', () => {
    expect(worker).toContain("script-src 'self' https://www.googletagmanager.com https://challenges.cloudflare.com")
    expect(worker).toContain("frame-src 'self' https://challenges.cloudflare.com")
    expect(envExample).toContain('VITE_TURNSTILE_SITE_KEY=')
  })
})
