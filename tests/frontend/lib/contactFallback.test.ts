import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { isIntakeUnavailable, resolveSalesEmail } from '../../../src/lib/contact'

// A fallback address is only safe if it is deliberate. An empty or malformed
// value must disable the fallback rather than render a link nobody reads.
describe('resolveSalesEmail', () => {
  it('accepts a plausible address and trims surrounding space', () => {
    expect(resolveSalesEmail(' sales@avenize.com ')).toBe('sales@avenize.com')
  })

  it('treats unset, empty and whitespace as "no fallback"', () => {
    expect(resolveSalesEmail(undefined)).toBeNull()
    expect(resolveSalesEmail(null)).toBeNull()
    expect(resolveSalesEmail('')).toBeNull()
    expect(resolveSalesEmail('   ')).toBeNull()
  })

  it('rejects anything that is not an address', () => {
    expect(resolveSalesEmail('sales')).toBeNull()
    expect(resolveSalesEmail('sales@')).toBeNull()
    expect(resolveSalesEmail('@avenize.com')).toBeNull()
    expect(resolveSalesEmail('sales at avenize.com')).toBeNull()
    expect(resolveSalesEmail('sales@avenize')).toBeNull()
  })
})

describe('isIntakeUnavailable', () => {
  it('recognises an undeployed function from the PostgREST error', () => {
    expect(isIntakeUnavailable('PGRST202: Could not find the function public.submit_public_lead')).toBe(true)
    expect(isIntakeUnavailable('no matches were found in the schema cache')).toBe(true)
    expect(isIntakeUnavailable('function public.submit_public_lead(jsonb) does not exist')).toBe(true)
  })

  it('does not treat a validation or rate-limit failure as an outage', () => {
    expect(isIntakeUnavailable('LEAD_RATE_LIMITED')).toBe(false)
    expect(isIntakeUnavailable('LEAD_INVALID_EMAIL')).toBe(false)
    expect(isIntakeUnavailable('new row violates row-level security policy')).toBe(false)
  })
})

describe('the form uses the fallback only when it is configured', () => {
  const page = readFileSync(join(__dirname, '..', '..', '..', 'src/pages/LeadCapture.tsx'), 'utf8')

  it('renders the direct-email block only behind the configured address', () => {
    expect(page).toMatch(/error && intakeUnavailable && SALES_EMAIL &&/)
    expect(page).toMatch(/Prefer email\?/)
  })

  it('never invents an address in the page', () => {
    expect(page).not.toMatch(/sales@avenize\.com|hello@avenize\.com/)
    expect(page).toMatch(/from '\.\.\/lib\/contact'/)
  })
})
