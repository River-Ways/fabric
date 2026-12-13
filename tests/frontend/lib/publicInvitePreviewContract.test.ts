import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('public invitation preview boundary', () => {
  it('uses the dedicated token-scoped preview RPC before account creation', () => {
    const join = readFileSync('src/pages/Join.tsx', 'utf8')
    const callback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
    expect(join).toContain("supabase.rpc('get_public_invite_preview', { p_token: inviteId })")
    expect(join).not.toContain("supabase.rpc('get_invite_info'")
    expect(join).toContain('const loginWithInvite = inviteId')
    expect(join).toContain('session ? void acceptExistingInvite() : setStep(\'account\')')
    expect(join).toContain('if (currentEmail !== invitedEmail)')
    expect(join).toContain('const mfa = await getUserMfa(session)')
    expect(join).toContain('if (mfaRequired(mfa) && !isMfaVerified(session.user.id))')
    expect(join).toContain('navigate(loginWithInvite, { replace: true })')
    expect(callback).toContain('const pendingInviteToken = pendingRedirect?.match(/^\\/join\\/([0-9a-f]{64})$/)?.[1] ?? null')
    expect(join).toContain("supabase.auth.signOut({ scope: 'local' })")
    expect(join).not.toContain('supabase.auth.signOut()')
  })

  it('keeps anonymous preview separate from authenticated acceptance', () => {
    const migration = readFileSync('supabase/migrations/20261213000000_public_invite_preview_rpc.sql', 'utf8')
    expect(migration).toMatch(/length\(btrim\(p_token\)\) = 64/)
    expect(migration).toMatch(/i\.used = false/)
    expect(migration).toMatch(/i\.expires_at > now\(\)/)
    expect(migration).toMatch(/GRANT EXECUTE ON FUNCTION public\.get_public_invite_preview\(text\) TO anon, authenticated/)
    expect(migration).toMatch(/business_name text[\s\S]*role text[\s\S]*email text/)
    expect(migration).not.toContain('p_business_id')
  })
})
