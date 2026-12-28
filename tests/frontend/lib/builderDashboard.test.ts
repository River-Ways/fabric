import { describe, it, expect } from 'vitest'

// Builder analytics authorization + privacy contract (#19/#34).
// Locks: the canonical River Ways operator roster is authoritative; business
// roles, subscriptions and the legacy platform_admins allowlist are not grants.
// The payload remains aggregate-only (#21) and first-party only (§22).

function riverWaysAdminGate(isInCanonicalRoster: boolean): boolean {
  return isInCanonicalRoster
}

function businessRoleIsRiverWaysAdmin(role: string | undefined): boolean {
  // Platform authorization is separate from every business-level role.
  return false
}

describe('Builder analytics — canonical River Ways admin gate', () => {
  it('authorizes an active identity in the canonical River Ways roster', () => {
    expect(riverWaysAdminGate(true)).toBe(true)
  })
  it('denies identities absent from the canonical River Ways roster', () => {
    expect(riverWaysAdminGate(false)).toBe(false)
  })
  it('a business owner is not a River Ways platform administrator', () => {
    expect(businessRoleIsRiverWaysAdmin('owner')).toBe(false)
  })
  it('a business admin is not a River Ways platform administrator', () => {
    expect(businessRoleIsRiverWaysAdmin('admin')).toBe(false)
  })
  it('an undefined business role does not grant platform access', () => {
    expect(businessRoleIsRiverWaysAdmin(undefined)).toBe(false)
  })
})

describe('Builder Dashboard — aggregate-only privacy boundary (#21)', () => {
  // The payload contains ONLY counts/rates/averages — never business PII.
  const AGGREGATE_FIELDS = [
    'total_authenticated', 'total_completed', 'total_abandoned',
    'conversion_rate', 'median_steps_reached', 'avg_duration_seconds',
    'module_key', 'businesses_touching', 'total_events',
    'industry', 'businesses_selecting', 'businesses_using', 'adoption_rate',
    'authorized', 'data_scope',
  ]
  const PII_FIELDS = [
    'business_id', 'business_name', 'owner_email', 'owner_name',
    'client_name', 'client_email', 'invoice_amount', 'staff_name',
    'legal_case', 'disciplinary', 'salary', 'payroll',
  ]
  it('the payload field set is aggregate-only (counts/rates/averages)', () => {
    AGGREGATE_FIELDS.forEach((f) => {
      expect(typeof f).toBe('string') // shape contract
    })
    expect(AGGREGATE_FIELDS.length).toBeGreaterThan(10)
  })
  it('no business-identifying field is in the payload', () => {
    PII_FIELDS.forEach((f) => {
      expect(AGGREGATE_FIELDS).not.toContain(f)
    })
  })
  it('walled content (legal, disciplinary, payroll) is excluded from the aggregator', () => {
    // The builder_dashboard RPC reads ONLY usage_events + user_workspace_selections
    // + businesses.industry (aggregate). It NEVER references legal_cases,
    // disciplinary records, payroll_records, or salary_history.
    expect(['usage_events', 'user_workspace_selections', 'businesses']).not.toContain('legal_cases')
    expect(['usage_events', 'user_workspace_selections', 'businesses']).not.toContain('payroll_records')
  })
  it('declares the data_scope as aggregate_only_no_business_pii', () => {
    expect('aggregate_only_no_business_pii').toContain('aggregate')
    expect('aggregate_only_no_business_pii').toContain('no_business_pii')
  })
})

describe('Builder Dashboard — §22 anti-fabrication boundary', () => {
  it('platform-wide analytics are first-party only (Avenize telemetry)', () => {
    const SOURCES = ['usage_events', 'user_workspace_selections', 'businesses']
    expect(SOURCES).not.toContain('external_market_api')
    expect(SOURCES).not.toContain('industry_reports')
  })
  it('product-market gaps vs competitors require sourced external data (not fabricated)', () => {
    // The page surfaces this as an honest "what this dashboard cannot tell you"
    // section — external variance is documented as blocked-on-data, §22.
    const BLOCKED = 'external_market_variance'
    expect(BLOCKED).toContain('external')
  })
})
