# Billing read RLS gate hardening

Date: 2026-11-22

## Candidate identity

- PR: [#806](https://github.com/akinsify00511-cpu/fabric/pull/806)
- Branch: `openhands/billing-read-membership-guard`
- Base: `main` at `4c2f8565e3537491b9212b8e4d92f6a255358579`
- Checker + test head before this evidence note: `15d5495011430345866f02032fa9831aa1b78529`
- Tree before this evidence note: `b8c980b1f961546998658d0640426ab9fbf1aca5`

## Finding and correction

The billing checker replayed CREATE/DROP POLICY statements and validated active-membership predicates, but it did not track whether row-level security remained enabled on the three billing tables. A later `ALTER TABLE ... DISABLE ROW LEVEL SECURITY` could therefore leave guarded policies present while PostgreSQL ignored them.

The checker now tracks the last literal `ALTER TABLE [IF EXISTS] [ONLY] [public.]table ENABLE|DISABLE ROW LEVEL SECURITY` statement in migration filename order. It fails closed if RLS is missing or disabled for any of:
- `business_subscriptions`
- `subscription_payments`
- `subscription_invoices`

The synthetic guarded fixture now enables RLS. A new adversarial fixture disables RLS after the guarded policies and must fail. The Vitest assertion was updated from 13 to 14 fixtures.

Files changed:
- `scripts/check_billing_read_policies.py`
- `tests/security/billing-read-policies.test.ts`

## Verification boundary

- Source read-back confirms the new state tracking, fail-closed checks, negative fixture, updated test expectation, and existing blocking Schema Drift workflow step.
- A focused Python regex harness parsed four representative forms: unqualified ENABLE, schema-qualified lowercase ENABLE, IF EXISTS + quoted table ENABLE, and ONLY + schema-qualified DISABLE (4/4).
- Full checker execution, the 14-fixture Python self-test, and Vitest have **not** been run on this updated head.
- The previous exact-head GitHub Actions attempt for PR #806 failed before job steps (`steps: null`, `logs_url: null`). That prior result does not certify this new head.
- No database was contacted and no migration was applied.

## Next required verification

Run the checker and all 14 adversarial fixtures on the exact updated PR head, then run the disposable PostgreSQL 15/17 migration replay and compare grants and effective RLS policies. No production changes are authorized.
