import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { consumePendingPostLoginDestination, persistPendingPostLoginDestination, resolvePostLoginDestination } from '../../../src/lib/loginRedirect'

describe('post-login destination', () => {
  it('guards navigation against double effect execution after consuming a one-time redirect', () => {
    const login = readFileSync('src/pages/Login.tsx', 'utf8')
    expect(login).toContain('postLoginNavigationStarted.current')
    expect(login).toMatch(/postLoginNavigationStarted\.current\s*=\s*true[\s\S]*?navigate\(resolveDestination\(membership\)/)
  })

  it('preserves the selected plan and billing details after checkout login', () => {
    expect(resolvePostLoginDestination(
      '/upgrade?plan=team&billing=yearly&currency=USD',
      'member',
    )).toBe('/upgrade?plan=team&billing=yearly&currency=USD')
  })

  it('returns authenticated users to a validated invitation after sign-in', () => {
    const invitePath = `/join/${'a'.repeat(40)}`
    expect(resolvePostLoginDestination(invitePath, 'member')).toBe(invitePath)
    expect(resolvePostLoginDestination(invitePath, 'onboarding_required')).toBe(invitePath)
    expect(resolvePostLoginDestination('/join/not-a-token', 'member')).toBe('/app')
  })

  it('keeps invitation details private until authenticated acceptance', () => {
    const signup = readFileSync('src/pages/Signup.tsx', 'utf8')
    const join = readFileSync('src/pages/Join.tsx', 'utf8')
    const callback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
    const supabase = readFileSync('src/lib/supabase.ts', 'utf8')

    const signupSubmit = signup.slice(signup.indexOf('const handleSubmit'), signup.indexOf('const handleResendEmail'))
    expect(signupSubmit).not.toContain("navigate('/onboarding'")
    expect(signupSubmit).toContain('setLoading(false)')
    expect(join).not.toContain("rpc('get_invite_info'")
    expect(join).toContain("rpc('accept_invite'")
    expect(join).toContain('onClick={() => void acceptInvitation(session')
    expect(join).toContain('getUserMfa')
    expect(join).toContain('getUserMfaStrict')
    expect(join).toContain('mfaRequired(mfa)')
    expect(join).toContain('emailRedirectTo:')
    expect(callback).toContain("searchParams.get('token')")
    expect(callback).toContain("rpc('accept_invite'")
    expect(callback).toContain('inviteToken ? await getUserMfaStrict(activeSession)')
    expect(callback).toContain('await refreshStaff()')
    expect(supabase).toContain('getAvenizeSignupRedirect')
    expect(supabase).toContain('redirect.searchParams.set(\'token\', token)')
  })

  it('preserves a safe in-app destination', () => {
    expect(resolvePostLoginDestination('/app/finance?tab=reports', 'member'))
      .toBe('/app/finance?tab=reports')
  })

  it('does not return to checkout when membership resolution failed', () => {
    expect(resolvePostLoginDestination('/upgrade?plan=team', 'error')).toBe('/app')
  })

  it('does not send deactivated memberships to checkout', () => {
    expect(resolvePostLoginDestination('/upgrade?plan=team', 'deactivated')).toBe('/app')
  })

  it('sends new members through onboarding and preserves checkout as a return target', () => {
    expect(resolvePostLoginDestination('/upgrade?plan=team&billing=monthly', 'onboarding_required'))
      .toBe('/onboarding?returnTo=%2Fupgrade%3Fplan%3Dteam%26billing%3Dmonthly')
  })

  it('routes new members to onboarding when the redirect is not allowed', () => {
    expect(resolvePostLoginDestination('https://attacker.example', 'onboarding_required'))
      .toBe('/onboarding')
  })

  it('rejects protocol-relative and backslash redirect tricks', () => {
    expect(resolvePostLoginDestination('//attacker.example', 'member')).toBe('/app')
    expect(resolvePostLoginDestination('/app\\\\attacker.example', 'member')).toBe('/app')
  })

  it('does not treat nested upgrade paths as checkout returns', () => {
    expect(resolvePostLoginDestination('/upgrade/other', 'member')).toBe('/app')
  })


  it('persists a safe checkout return for OAuth and consumes it once', () => {
    const values = new Map<string, string>()
    const storage = {
      getItem: (key: string) => values.get(key) ?? null,
      setItem: (key: string, value: string) => { values.set(key, value) },
      removeItem: (key: string) => { values.delete(key) },
    }
    persistPendingPostLoginDestination('/upgrade?plan=team&billing=yearly&currency=USD', storage, 1000)
    expect(consumePendingPostLoginDestination(storage, 2000))
      .toBe('/upgrade?plan=team&billing=yearly&currency=USD')
    expect(consumePendingPostLoginDestination(storage, 2001)).toBeNull()
  })

  it('expires pending OAuth destinations and rejects unsafe stored values', () => {
    const values = new Map<string, string>()
    const storage = {
      getItem: (key: string) => values.get(key) ?? null,
      setItem: (key: string, value: string) => { values.set(key, value) },
      removeItem: (key: string) => { values.delete(key) },
    }
    persistPendingPostLoginDestination('/upgrade?plan=team', storage, 1000)
    expect(consumePendingPostLoginDestination(storage, 1000 + 10 * 60 * 1000 + 1)).toBeNull()
    values.set('avenize_post_login_redirect', JSON.stringify({ destination: '//attacker.example', createdAt: 2000 }))
    expect(consumePendingPostLoginDestination(storage, 2500)).toBeNull()
  })

  it('does not break sign-in when browser storage is unavailable', () => {
    const blockedStorage = {
      getItem: () => { throw new Error('storage blocked') },
      setItem: () => { throw new Error('storage blocked') },
      removeItem: () => { throw new Error('storage blocked') },
    }
    expect(() => persistPendingPostLoginDestination('/upgrade?plan=team', blockedStorage, 1000)).not.toThrow()
    expect(consumePendingPostLoginDestination(blockedStorage, 1000)).toBeNull()
  })

  it('uses the normal member destination when no redirect is requested', () => {
    expect(resolvePostLoginDestination(null, 'member')).toBe('/app')
  })
})
