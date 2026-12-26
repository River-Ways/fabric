import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const read = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8')

describe('Supabase Auth CAPTCHA contract', () => {
  it('renders Cloudflare Turnstile and fails closed without a site key', () => {
    const component = read('../../src/components/TurnstileCaptcha.tsx')
    expect(component).toContain('challenges.cloudflare.com/turnstile')
    expect(component).toContain('VITE_TURNSTILE_SITE_KEY')
    expect(component).toContain('onToken(null)')
    expect(component).toContain('missing its Turnstile site key')
  })

  it.each([
    ['password login', '../../src/pages/Login.tsx', 'signInWithPassword'],
    ['workspace signup', '../../src/pages/Signup.tsx', 'auth.signUp'],
    ['invitation signup', '../../src/pages/Join.tsx', 'auth.signUp'],
    ['password recovery', '../../src/pages/ForgotPassword.tsx', 'resetPasswordForEmail'],
  ])('passes a Turnstile token to %s', (_name, path, method) => {
    const source = read(path)
    expect(source).toContain('TurnstileCaptcha')
    expect(source).toContain('captchaToken')
    expect(source).toContain(method)
  })
})
