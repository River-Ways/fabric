import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { isPasswordRecoverySignal } from '../../../src/lib/authRecovery'

describe('password recovery callback detection', () => {
  it('recognizes the recovery query used by the PKCE callback', () => {
    expect(isPasswordRecoverySignal({ search: '?code=one-time-code&type=recovery' })).toBe(true)
  })

  it('recognizes the PASSWORD_RECOVERY auth event when query metadata is absent', () => {
    expect(isPasswordRecoverySignal({ search: '?code=one-time-code', authEvent: 'PASSWORD_RECOVERY' })).toBe(true)
  })

  it('recognizes a recovery type in a legacy URL fragment', () => {
    expect(isPasswordRecoverySignal({ search: '', hash: '#access_token=redacted&type=recovery' })).toBe(true)
  })

  it('does not classify ordinary sign-in or confirmation callbacks as recovery', () => {
    expect(isPasswordRecoverySignal({ search: '?code=one-time-code&type=signup' })).toBe(false)
    expect(isPasswordRecoverySignal({ search: '?code=one-time-code' })).toBe(false)
    expect(isPasswordRecoverySignal({ search: '', authEvent: 'SIGNED_IN' })).toBe(false)
  })
})

describe('auth callback recovery wiring', () => {
  it('subscribes to PASSWORD_RECOVERY before processing the callback code', () => {
    const source = readFileSync(resolve(process.cwd(), 'src/pages/AuthCallback.tsx'), 'utf8')
    expect(source.indexOf("onAuthStateChange((event)")).toBeGreaterThanOrEqual(0)
    expect(source.indexOf("onAuthStateChange((event)")).toBeLessThan(
      source.indexOf('const completeCallback = async () =>'),
    )
    expect(source).toContain('authEvent: authEventRef.current')
  })
})
