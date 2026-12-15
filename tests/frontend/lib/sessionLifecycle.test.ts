import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import {
  securityEventLabel,
  securityEventTone,
  SECURITY_EVENT_TYPES,
  type SecurityEvent,
} from '../../../src/lib/securityEvents'

const authContext = readFileSync('src/lib/AuthContext.tsx', 'utf8')
const securitySettings = readFileSync('src/pages/SecuritySettings.tsx', 'utf8')
const migration = readFileSync('supabase/migrations/zzzc_my_security_events.sql', 'utf8')

function event(over: Partial<SecurityEvent>): SecurityEvent {
  return {
    id: 'e1',
    event_type: 'login_success',
    success: true,
    created_at: new Date().toISOString(),
    metadata: {},
    ...over,
  }
}

describe('session lifecycle — sign out vs sign out all devices', () => {
  // The defect this guards: signing out of one browser must not end a session
  // the same person holds on another device. The default Supabase signOut scope
  // is 'global', so an omitted scope silently does exactly that.
  it('signOut is explicitly local-scoped', () => {
    expect(authContext).toMatch(/signOut\(\{\s*scope:\s*'local'\s*\}\)/)
  })

  it('signOutAllDevices is explicitly global-scoped', () => {
    expect(authContext).toMatch(/signOut\(\{\s*scope:\s*'global'\s*\}\)/)
  })

  it('both sign-out paths tear down the same local session state', () => {
    // A shared teardown is what stops a newly added per-session cache from
    // being cleared on one path and missed on the other.
    expect(authContext).toMatch(/const clearLocalSession\s*=\s*useCallback/)
    const teardownCalls = authContext.match(/clearLocalSession\(/g) ?? []
    // exactly one call per sign-out path
    expect(teardownCalls.length).toBe(2)
  })

  it('reports a failed global revocation instead of claiming success', () => {
    // Supabase cannot revoke an already-issued access token, so the caller must
    // be able to say "you are still signed in here" rather than assert success.
    expect(authContext).toMatch(/signOutAllDevices[\s\S]{0,900}?return false/)
    expect(authContext).toMatch(/signOutAllDevices[\s\S]{0,900}?return true/)
  })

  it('exposes signOutAllDevices on the auth context contract', () => {
    expect(authContext).toMatch(/signOutAllDevices:\s*\(\)\s*=>\s*Promise<boolean>/)
  })

  it('clears both pending recovery records on sign-out', () => {
    // The defect this guards: avenize_pending_verification and
    // avenize_pending_invite are scoped to the account that created them. Without
    // clearing them here, a half-finished signup or invite from the previous
    // account survives on the browser and resurfaces for whoever signs in next.
    // Both belong in the shared teardown, so neither path can miss one.
    const teardown = authContext.match(/const clearLocalSession[\s\S]*?\n  \}, \[\]\)/)
    expect(teardown, 'clearLocalSession not found').not.toBeNull()
    expect(teardown![0]).toMatch(/clearPendingVerification\(\)/)
    expect(teardown![0]).toMatch(/clearPendingInvite\(\)/)
  })
})

describe('security settings — sign out all devices control is live', () => {
  // The defect this guards: the control rendered as a button with no handler,
  // so it looked actionable and did nothing.
  it('the control has a click handler', () => {
    expect(securitySettings).toMatch(/onClick=\{handleSignOutAllDevices\}/)
  })

  it('the handler confirms before ending every session', () => {
    expect(securitySettings).toMatch(/handleSignOutAllDevices[\s\S]{0,400}?window\.confirm/)
  })

  it('a failed revocation surfaces an alert rather than a success toast', () => {
    expect(securitySettings).toMatch(/signOutAllState === 'failed'/)
    expect(securitySettings).toMatch(/role="alert"/)
  })

  it('does not call the provider sign-out without the all-devices intent', () => {
    expect(securitySettings).toMatch(/const \{ session, signOutAllDevices \} = useAuth\(\)/)
  })
})

describe('security activity log reads the caller-scoped source', () => {
  it('the panel loads own security events, not business audit logs alone', () => {
    expect(securitySettings).toMatch(/fetchMySecurityEvents\(/)
    expect(securitySettings).toMatch(/securityEvents\.map\(/)
  })

  it('an employee-readable empty state is shown for the security list', () => {
    expect(securitySettings).toMatch(/No sign-in activity recorded yet/)
  })

  it('business record changes are hidden when there are none', () => {
    // audit_logs is owner/admin-only; showing an empty section to an employee
    // would read as a broken panel rather than a permission boundary.
    expect(securitySettings).toMatch(/\{auditLogs\.length > 0 && \(/)
  })
})

describe('my_security_events RPC contract', () => {
  it('is SECURITY DEFINER because the table is revoked from clients', () => {
    expect(migration).toMatch(/security definer/)
  })

  it('scopes strictly to the caller', () => {
    expect(migration).toMatch(/e\.user_id = \(select auth\.uid\(\)\)/)
  })

  it('does not accept a user id parameter', () => {
    expect(migration).not.toMatch(/p_user_id/)
  })

  it('is callable by authenticated users only', () => {
    expect(migration).toMatch(/revoke all on function public\.my_security_events\(integer\) from public, anon/)
    expect(migration).toMatch(/grant execute on function public\.my_security_events\(integer\) to authenticated/)
  })

  it('bounds the result set', () => {
    expect(migration).toMatch(/greatest\(1, least\(coalesce\(p_limit, 50\), 200\)\)/)
  })
})

describe('security event presentation', () => {
  it('labels known event types in plain language', () => {
    expect(securityEventLabel('login_failed')).toBe('Failed sign-in attempt')
    expect(securityEventLabel('login_success')).toBe('Signed in')
    expect(securityEventLabel('passkey_registered')).toBe('Passkey added')
  })

  it('humanises an unknown server event rather than blanking it', () => {
    expect(securityEventLabel('token_reuse_detected')).toBe('Token Reuse Detected')
  })

  it('a failed attempt is danger regardless of event type', () => {
    expect(securityEventTone(event({ event_type: 'login_success', success: false }))).toBe('danger')
  })

  it('a successful sign-in is success and other successes are neutral', () => {
    expect(securityEventTone(event({ event_type: 'login_success', success: true }))).toBe('success')
    expect(securityEventTone(event({ event_type: 'passkey_revoked', success: true }))).toBe('neutral')
  })

  it('declares the event vocabulary the auth protocol writes', () => {
    expect(SECURITY_EVENT_TYPES).toContain('login_failed')
    expect(SECURITY_EVENT_TYPES).toContain('login_success')
  })
})
