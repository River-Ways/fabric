import { describe, it, expect } from 'vitest'
import {
  isTestPayment,
  matchesLedgerWithCustomerFee,
  SQL_IS_E2E_TEST,
} from '../../../supabase/functions/_shared/paymentsCore'

describe('isTestPayment — evidence-based E2E classification', () => {
  it('classifies the exact identity the production gate provisions', () => {
    // scripts/e2e-production.sh: EMAIL="e2e-${STAMP}@example.com"
    expect(isTestPayment({ providerEmail: 'e2e-1758800001@example.com' })).toBe(true)
    expect(isTestPayment({ providerEmail: 'E2E-1758800001@EXAMPLE.com' })).toBe(true)
  })

  it('classifies explicit test markers even without an example.com identity', () => {
    expect(isTestPayment({ metadata: { test: true } })).toBe(true)
    expect(isTestPayment({ metadata: { is_test: true } })).toBe(true)
    expect(isTestPayment({ metadata: { source: 'production_e2e' } })).toBe(true)
  })

  it('never classifies a genuine customer as test', () => {
    expect(isTestPayment({ providerEmail: 'christopher.martinez@gmail.com' })).toBe(false)
    expect(isTestPayment({ providerEmail: 'richard.johnson@yahoo.com' })).toBe(false)
    expect(isTestPayment({ providerEmail: 'ops@avenize.com' })).toBe(false)
  })

  it('requires positive evidence and never infers test status', () => {
    expect(isTestPayment({})).toBe(false)
    expect(isTestPayment({ metadata: {} })).toBe(false)
    expect(isTestPayment({ metadata: { test: false } })).toBe(false)
    expect(isTestPayment({ providerEmail: null })).toBe(false)
    // A local part that merely starts with e2e on a real domain is not proof.
    expect(isTestPayment({ providerEmail: 'e2e-team@customerdemo.com' })).toBe(false)
  })

  it('exposes a SQL predicate consistent with the TypeScript classifier', () => {
    expect(SQL_IS_E2E_TEST).toContain("metadata->>'test'")
    expect(SQL_IS_E2E_TEST).toContain("metadata->>'source','') = 'production_e2e'")
    expect(SQL_IS_E2E_TEST).toContain('example\\.(com|org|net)$')
  })
})

describe('matchesLedgerWithCustomerFee — customer-paid fees (Pass fees to customers)', () => {
  it('settles when the customer pays the fee on top of the requested amount', () => {
    // Avenize asked for ₦16,026.25; Paystack charged the customer ₦16,150 gross.
    expect(matchesLedgerWithCustomerFee({
      requestedAmount: 1602625,
      chargedAmount: 1615000,
      ledgerAmountCents: 1602625,
      providerCurrency: 'NGN',
      ledgerCurrency: 'NGN',
    })).toBe(true)
  })

  it('settles when no fee is passed (gross equals requested)', () => {
    expect(matchesLedgerWithCustomerFee({
      requestedAmount: 15000,
      chargedAmount: 15000,
      ledgerAmountCents: 15000,
      providerCurrency: 'NGN',
      ledgerCurrency: 'NGN',
    })).toBe(true)
  })

  it('rejects an underpayment below the requested amount', () => {
    expect(matchesLedgerWithCustomerFee({
      requestedAmount: 15000,
      chargedAmount: 14900,
      ledgerAmountCents: 15000,
      providerCurrency: 'NGN',
      ledgerCurrency: 'NGN',
    })).toBe(false)
  })

  it('rejects a requested amount that does not match the ledger', () => {
    expect(matchesLedgerWithCustomerFee({
      requestedAmount: 20000,
      chargedAmount: 20000,
      ledgerAmountCents: 15000,
      providerCurrency: 'NGN',
      ledgerCurrency: 'NGN',
    })).toBe(false)
  })

  it('rejects a currency mismatch and a missing ledger amount', () => {
    expect(matchesLedgerWithCustomerFee({
      requestedAmount: 15000,
      chargedAmount: 15000,
      ledgerAmountCents: 15000,
      providerCurrency: 'USD',
      ledgerCurrency: 'NGN',
    })).toBe(false)
    expect(matchesLedgerWithCustomerFee({
      requestedAmount: 15000,
      chargedAmount: 15000,
      ledgerAmountCents: null,
      providerCurrency: 'NGN',
      ledgerCurrency: 'NGN',
    })).toBe(false)
  })

  it('does not mask a fee-passed reconciliation as the old gross-charge bug did', () => {
    // Regression for the 5-minute cron reconciler comparing ledger against the
    // gross charge: this legitimately fee-passed transaction used to fail.
    const oldBuggyComparison = (gross: number, ledger: number) => gross === ledger
    const params = {
      requestedAmount: 15000,
      chargedAmount: 15225,
      ledgerAmountCents: 15000,
      providerCurrency: 'NGN',
      ledgerCurrency: 'NGN',
    }
    expect(oldBuggyComparison(params.chargedAmount, 15000)).toBe(false)
    expect(matchesLedgerWithCustomerFee(params)).toBe(true)
  })
})
