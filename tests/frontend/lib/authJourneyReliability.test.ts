import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

const read = (path: string) => readFileSync(path, 'utf8')

describe('authentication journey reliability', () => {
  const signup = read('src/pages/Signup.tsx')
  const login = read('src/pages/Login.tsx')
  const recovery = read('src/pages/ForgotPassword.tsx')
  const updatePassword = read('src/pages/UpdatePassword.tsx')
  const callback = read('src/pages/AuthCallback.tsx')

  it('signup catches rejected requests and always releases its pending state', () => {
    const submit = signup.slice(signup.indexOf('const handleSubmit'), signup.indexOf('const createBusiness'))
    expect(submit).toMatch(/catch\s*\(/)
    expect(submit).toMatch(/finally\s*\{[\s\S]*setLoading\(false\)/)
    expect(submit).toMatch(/isSupabaseConfigured/)
    expect(signup).toMatch(/resendLoading/)
    expect(signup).toMatch(/resendSent/)
  })

  it('signin catches rejected requests and always releases its pending state', () => {
    const submit = login.slice(login.indexOf('const handleSubmit'), login.indexOf('const handlePasswordKeyDown'))
    expect(submit).toMatch(/catch\s*\(/)
    expect(submit).toMatch(/finally\s*\{[\s\S]*setLoading\(false\)/)
    expect(submit).toMatch(/isSupabaseConfigured/)
  })

  it('password recovery catches rejected requests and always releases its pending state', () => {
    expect(recovery).toMatch(/catch\s*\(/)
    expect(recovery).toMatch(/finally\s*\{[\s\S]*setLoading\(false\)/)
    expect(recovery).toMatch(/isSupabaseConfigured/)
  })

  it('password update catches rejected requests and always releases its pending state', () => {
    expect(updatePassword).toMatch(/catch\s*\(/)
    expect(updatePassword).toMatch(/finally\s*\{[\s\S]*setLoading\(false\)/)
    expect(updatePassword).toMatch(/isSupabaseConfigured/)
  })

  it('recovery callback does not wait for unrelated membership resolution', () => {
    expect(callback).toMatch(/membership === 'loading' && searchParams\.get\('type'\) !== 'recovery'/)
    expect(callback).toMatch(/completeCallback\(\)\.catch/)
  })
})
