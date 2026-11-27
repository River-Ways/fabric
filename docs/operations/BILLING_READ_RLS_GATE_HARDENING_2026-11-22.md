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

The checker tracks the last literal `ALTER TABLE [IF EXISTS] [ONLY] [public.]table ENABLE|DISABLE ROW LEVEL SECURITY` statement in migration filename order. It also recognizes quoted and unquoted `public` schema qualifiers consistently in `CREATE/DROP POLICY`, RLS changes, and `CREATE OR REPLACE FUNCTION` resolver definitions. Quoted identifiers therefore cannot hide a later policy replacement, RLS disable, or resolver weakening. It fails closed if RLS is missing or disabled for any of:
- `business_subscriptions`
- `subscription_payments`
- `subscription_invoices`

The synthetic guarded fixture now enables RLS. Three additional adversarial fixtures prove that a quoted-schema policy replacement, quoted-schema RLS disable, and quoted-schema resolver replacement all fail. The self-test now covers 17 fixtures.

Files changed:
- `scripts/check_billing_read_policies.py`
- `tests/security/billing-read-policies.test.ts`

## Verification boundary

- Source read-back confirms the new state tracking, fail-closed checks, negative fixture, updated test expectation, and existing blocking Schema Drift workflow step.
- A focused Python harness executed the exact committed schema/policy/RLS/function regex patterns against seven representative forms, including quoted-schema DROP/CREATE POLICY, RLS disable, and resolver replacement (7/7). This is parser-level evidence, not a full checker or database test.
- Full checker execution, the 17-fixture Python self-test, and Vitest have **not** been run on this updated head.
- The previous exact-head GitHub Actions attempt for PR #806 failed before job steps (`steps: null`, `logs_url: null`). That prior result does not certify this new head.
- No database was contacted and no migration was applied.

## Quoted-schema follow-up — 2026-11-22

The earlier candidate identity above records the pre-hardening checker/test snapshot. The exact follow-up code history is separate:

| Commit | Parent | Tree | Scope |
| --- | --- | --- | --- |
| `3588f8b23aea3c53a3a8f1534d119a91b888dc06` | `becd9d51a36a1571c0dda6d0057077ee647633e0` | `7659b9bdb21891ada5dbb687755d4547baa82f04` | Quoted `public` schema support in policy, RLS and resolver recognizers; three adversarial fixtures |
| `15b6f988034624b94e900b9bd6c252dffd3bcf3a` | `3588f8b23aea3c53a3a8f1534d119a91b888dc06` | `b42cbe2b31eb02ddc9f4e824254e48082f144946` | Correct SQL-language fixture body and updated evidence |

The code candidate verified at source level is `15b6f988034624b94e900b9bd6c252dffd3bcf3a`, tree `b42cbe2b31eb02ddc9f4e824254e48082f144946`. It changes only:

- `scripts/check_billing_read_policies.py`
- `tests/security/billing-read-policies.test.ts`
- this evidence document

Verification actually executed against the committed regex patterns: **7/7** representative parser cases passed; Python AST parsing of the three new adversarial fixture definitions passed. These checks do not replace the full checker, 17-fixture self-test, Vitest, or database replay; none of those was executed in this run.

Exact-head Actions evidence for code candidate `15b6f988034624b94e900b9bd6c252dffd3bcf3a`: Schema Drift run [`45030411017`](https://github.com/akinsify00511-cpu/fabric/actions/runs/45030411017) and CI run [`45030411051`](https://github.com/akinsify00511-cpu/fabric/actions/runs/45030411051) concluded failure. The `billing-read-policies` job `137232556642` returned an empty step list; its log endpoint returned `BlobNotFound`. No test execution or pass is inferred from those runs.

## Next required verification

Run the checker and all 17 adversarial fixtures on the exact updated PR head, then run the disposable PostgreSQL 15/17 migration replay and compare grants and effective RLS policies. No production changes are authorized.


## 2026-11-27 — reject boolean OR bypasses in billing authorization guards

A focused adversarial review found two false-negative shapes in the static checker:

1. A billing policy could contain a correct `EXISTS (SELECT ... get_current_staff() ...)` and append `OR true`; the previous resolver-presence regex still found the valid branch and accepted the policy.
2. The resolver checker could find caller identity and both active flags somewhere in the function body without proving they were conjunctive in the same `WHERE` clause. A trailing `OR true` could therefore bypass offboarding.

The checker now:
- Extracts the `USING (...)` expression, ignores quoted string contents, and rejects any `OR` branch before accepting the active resolver binding.
- Extracts the resolver's caller-scoped `WHERE` clause and requires `user_id = auth.uid()` plus both active flags in that same clause.
- Rejects `OR` in the resolver's active-membership predicate.
- Adds two committed adversarial fixtures; the self-test expectation is now 26 fixtures.

Exact code candidate:
- PR #806, branch `openhands/billing-read-membership-guard`
- Code commit: `40e39b98b1eda36f60d08a11d48fff9a3a2e1b25`
- Code tree: `426159e5a8acbfa56f4dfdbb4d9e8879ba5c8fde`
- Parent: `366b7f7077c9e8e3daefd1590d85da8996eb1cd9`
- Checker blob: `6c42fe171b9615fff0dded2cf6f5dad3430dc5fd`
- Vitest blob: `e7943b7e15c6c0f74c7b6a498b2cdd81dfbede93`

Verification executed locally:
- Python syntax compilation of a focused reproduction of the exact new policy/resolver guard logic: PASS.
- Four targeted cases: safe billing policy PASS; `USING (... OR true)` bypass rejected; safe resolver PASS; resolver `WHERE (... OR true)` bypass rejected — **4/4 PASS**.
- These are targeted isolated reproductions, not execution of the full checker or the committed 26-fixture suite.

Not executed:
- `python3 scripts/check_billing_read_policies.py --self-test` on the full committed checker (26 fixtures).
- Vitest `tests/security/billing-read-policies.test.ts`.
- Full migration-tree checker, PostgreSQL 15/17 replay, or deactivated-staff RLS runtime test.
- GitHub Actions on this exact head. Run [46009992646](https://github.com/akinsify00511-cpu/fabric/actions/runs/46009992646) created the `billing-read-policies` job `140542753777`, but its step list was empty. CI run [46009991534](https://github.com/akinsify00511-cpu/fabric/actions/runs/46009991534) also returned empty steps for the sampled Type Check job. This is pre-step runner infrastructure failure, not a test verdict.

Current main observed 2026-11-27: `ee853666ec98fde08273db0f83dad35f6829b227`, tree `5e585da392eea10620c3b3d3c2d262a9e3d6702d`. PR base remains main; original merge-base is `4c2f8565e3537491b9212b8e4d92f6a255358579`; current comparison is 34 ahead / 2 behind. No rebase or force-push.

The migration remains absent from the approved convergence set. No migration, manifest, production database, billing setting, payment, or deployment was changed. PR remains draft. Independent security review and owner approval of the migration's apply scope remain required.
