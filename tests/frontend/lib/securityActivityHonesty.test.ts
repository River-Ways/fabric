import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

// Regression guard for a misleading security surface.
//
// `my_security_events` is absent in production, so the read fails. The fetch
// used to swallow the error and return `[]`, and the panel rendered that as
// "No sign-in activity recorded yet" — a statement about the account's security
// history derived from a failure to read it. Absence of evidence was presented
// as evidence of absence.
//
// The contract: the fetch distinguishes "read, and it is empty" from "could not
// read", and the panel says which one it is.
const ROOT = join(__dirname, '..', '..', '..')
const read = (rel: string) => readFileSync(join(ROOT, rel), 'utf8')

describe('security activity panel never reports a read failure as "no activity"', () => {
  const lib = read('src/lib/securityEvents.ts')
  const page = read('src/pages/SecuritySettings.tsx')

  it('the fetch returns an unavailability flag, not a bare array', () => {
    expect(lib).toMatch(/SecurityEventsResult\s*=\s*\{\s*events:\s*SecurityEvent\[\];\s*unavailable:\s*boolean\s*\}/)
    expect(lib).toMatch(/return \{ events: \[\], unavailable: true \}/)
    expect(lib).toMatch(/unavailable: false \}/)
  })

  it('the fetch does not return a bare [] on error', () => {
    const fn = lib.slice(lib.indexOf('export async function fetchMySecurityEvents'))
    const errBranch = fn.slice(fn.indexOf('if (error)'), fn.indexOf('return { events: (Array'))
    expect(errBranch).not.toMatch(/^\s*return \[\]\s*$/m)
    expect(errBranch).toMatch(/unavailable: true/)
  })

  it('the page consumes the flag', () => {
    expect(page).toMatch(/const \{ events, unavailable: eventsUnavailable \} = await fetchMySecurityEvents/)
    expect(page).toMatch(/setSecurityEventsUnavailable\(eventsUnavailable\)/)
  })

  it('the empty state distinguishes unavailable from genuinely empty', () => {
    expect(page).toMatch(/securityEventsUnavailable \?/)
    expect(page).toContain('Sign-in activity could not be loaded')
    expect(page).toContain('This does not mean there has been no activity')
    // The "no activity" wording survives only in the genuinely-empty branch.
    const emptyBranch = page.slice(page.indexOf('securityEvents.length === 0'))
    const genuinelyEmpty = emptyBranch.slice(emptyBranch.indexOf(': ('), emptyBranch.indexOf('securityEvents.map'))
    expect(genuinelyEmpty).toContain('No sign-in activity recorded yet')
  })
})
