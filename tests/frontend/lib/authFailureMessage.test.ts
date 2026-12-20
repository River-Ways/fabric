import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { AUTH_COPY, describeAuthFailure } from '../../../src/lib/authFailureMessage'

const CONFIGURED = { configured: true }
const UNCONFIGURED = { configured: false }

describe('describeAuthFailure', () => {
  it('names the deployment, not the customer, when the build is unconfigured', () => {
    // A build without a Supabase URL points at a host that does not exist, so
    // every attempt fails at the network layer. Blaming the password would be
    // false and would send the customer into a retry loop.
    for (const error of [
      { message: 'Failed to fetch' },
      { message: 'Invalid login credentials' },
      new TypeError('Failed to fetch'),
    ]) {
      expect(describeAuthFailure(error, UNCONFIGURED)).toBe(AUTH_COPY.notConnected)
    }
  })

  it('turns transport failures into an actionable sentence', () => {
    for (const message of [
      'Failed to fetch',
      'Load failed',
      'NetworkError when attempting to fetch resource',
      'fetch failed',
      'TypeError: Failed to fetch',
    ]) {
      const copy = describeAuthFailure({ message }, CONFIGURED)
      expect(copy).toBe(AUTH_COPY.unreachable)
      expect(copy).not.toMatch(/fetch|typeerror|networkerror/i)
    }
  })

  it('keeps a genuine credentials failure specific', () => {
    expect(describeAuthFailure({ message: 'Invalid login credentials' }, CONFIGURED)).toBe(
      AUTH_COPY.badCredentials
    )
  })

  it('tells an unconfirmed user what to do next', () => {
    expect(describeAuthFailure({ message: 'Email not confirmed' }, CONFIGURED)).toBe(AUTH_COPY.unconfirmed)
  })

  it('tells a rate-limited user to wait instead of retrying immediately', () => {
    expect(describeAuthFailure({ message: 'Too many failed attempts' }, CONFIGURED)).toBe(AUTH_COPY.rateLimited)
  })

  it('turns a duplicate signup into a route to sign in', () => {
    expect(describeAuthFailure({ message: 'User already registered' }, CONFIGURED)).toBe(
      AUTH_COPY.alreadyRegistered
    )
  })

  it('preserves a specific provider message it has no better wording for', () => {
    const message = 'Signups not allowed for this instance'
    expect(describeAuthFailure({ message }, CONFIGURED)).toBe(message)
  })

  it('never returns raw transport noise for an unrecognised error', () => {
    const copy = describeAuthFailure({ message: 'Load failed' }, CONFIGURED)
    expect(copy).not.toBe('Load failed')
    expect(copy.length).toBeGreaterThan(20)
  })

  it('falls back to a temporary-outage sentence when there is nothing to say', () => {
    expect(describeAuthFailure(undefined, CONFIGURED)).toBe(AUTH_COPY.temporary)
    expect(describeAuthFailure({}, CONFIGURED)).toBe(AUTH_COPY.temporary)
  })

  it('accepts a plain string error as well as an error object', () => {
    expect(describeAuthFailure('Invalid login credentials', CONFIGURED)).toBe(AUTH_COPY.badCredentials)
  })

  it('uses the caller fallback for an unrecognised failure so specific recovery is not lost', () => {
    // A passkey failure on a device with no authenticator is not an outage.
    const passkeyFallback = 'Passkey sign-in failed. Use your password instead.'
    expect(describeAuthFailure({ message: 'NotSupportedError' }, { configured: true, fallback: passkeyFallback })).toBe(
      passkeyFallback
    )
    expect(describeAuthFailure(undefined, { configured: true, fallback: passkeyFallback })).toBe(passkeyFallback)
  })

  it('still reports a transport failure as unreachable even when a fallback is supplied', () => {
    // The fallback must not mask the truth about the network or the deployment.
    expect(
      describeAuthFailure({ message: 'Failed to fetch' }, { configured: true, fallback: 'Try again later.' })
    ).toBe(AUTH_COPY.unreachable)
    expect(
      describeAuthFailure({ message: 'Failed to fetch' }, { configured: false, fallback: 'Try again later.' })
    ).toBe(AUTH_COPY.notConnected)
  })
})

describe('configuration detection', () => {
  const read = (file: string) => readFileSync(join(process.cwd(), 'src', 'lib', file), 'utf8')

  it('treats an explicitly-set placeholder host as not configured', () => {
    // A copied .env can set the placeholder explicitly. Calling that
    // "configured" would tell the customer to check their own connection.
    const source = read('supabase.ts')
    expect(source).toContain('placeholder.supabase.co')
    expect(source).toMatch(/isRealSetting|isSupabaseConfigured/)
    expect(source).not.toMatch(/isSupabaseConfigured\s*=\s*Boolean\(\s*supabaseUrl\s*&&\s*supabaseAnonKey\s*\)/)
  })
})

describe('auth surfaces route failures through the helper', () => {
  const read = (file: string) => readFileSync(join(process.cwd(), 'src', 'pages', file), 'utf8')

  it('Login does not render the provider message verbatim', () => {
    const source = read('Login.tsx')
    expect(source).toContain('describeAuthFailure')
    expect(source).not.toMatch(/setError\(\s*(?:error|oauthError)\.message\s*\)/)
  })

  it('Signup does not render the provider message verbatim', () => {
    const source = read('Signup.tsx')
    expect(source).toContain('describeAuthFailure')
    expect(source).not.toMatch(/setError\(\s*(?:error|oauthError|signUpError)\.message\s*\)/)
  })

  it('both surfaces announce an unconfigured deployment before the customer tries', () => {
    for (const file of ['Login.tsx', 'Signup.tsx']) {
      const source = read(file)
      expect(source).toContain('isSupabaseConfigured')
      expect(source).toContain('auth-not-configured')
    }
  })

  it('the passkey path does not surface a raw device or transport message', () => {
    // loginWithPasskey throws; before the review this branch rendered
    // e.message verbatim, so an unconfigured build still said "Failed to fetch".
    const source = read('Login.tsx')
    expect(source).not.toMatch(/setError\(\s*msg\s*\|\|/)
    expect(source).toContain('Passkey sign-in failed. Use your password instead.')
  })

  it('the resend path explains the failure instead of a bare "Failed to resend email"', () => {
    const source = read('Signup.tsx')
    expect(source).not.toContain("setError('Failed to resend email')")
    expect(source).toContain('We could not resend the email')
  })
})
