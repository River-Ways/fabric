# Pricing & Revenue Management — Phase 0 Code Audit

Status: Initial source audit; runtime/live verification not performed in this audit
Workstream: PRICING-GOVERNANCE-001
Baseline: main at ee853666ec98fde08273db0f83dad35f6829b227
Date: 2026-12-30

## 1. Confirmed existing foundations

The repository already contains a central Avenize pricing architecture:
- pricing_tiers is the intended authoritative plan catalogue.
- get_pricing_tiers() exposes the public catalogue.
- plan_price_cents() resolves NGN checkout prices server-side.
- plan_price_usd_cents() resolves USD checkout prices server-side.
- subscription-management uses the NGN/USD server-side resolver for Paystack NGN checkout.
- paddle-checkout reads the USD catalogue and checks configured Paddle price IDs against the catalogue amount.
- paystack-plan-catalog-sync is protected by hasPlatformAdminAuthorization and synchronizes provider plans from the central catalogue.
- founding price lock is represented by business_subscriptions.price_locked and the stored subscription amount; the commercial constitution says locked renewals must not silently reprice.

This means the new module must extend the current architecture, not replace it with another pricing database.

## 2. Existing catalogue values found in source

The migration 20260818200000_pricing_engine.sql seeds the original NGN founding values:

| Plan code | NGN monthly | NGN yearly |
|---|---:|---:|
| starter | 15,000 | 150,000 |
| team | 48,000 | 480,000 |
| business | 112,000 | 1,120,000 |
| pro | 186,000 | 1,860,000 |
| scale | 380,000 | 3,800,000 |

The international pricing migration 20260915000000_international_usd_pricing.sql seeds the original USD values:

| Plan code | USD monthly | USD yearly |
|---|---:|---:|
| starter | 19.00 | 190.00 |
| team | 59.00 | 590.00 |
| business | 149.00 | 1,490.00 |
| pro | 299.00 | 2,990.00 |
| scale | 699.00 | 6,990.00 |

These are source-code migration seed values, not confirmation of the current live database values.

## 3. Confirmed code-level issues and required reconciliation

### P0 — Commercial values are duplicated in fallback presentation

src/pages/Pricing.tsx exports FALLBACK prices for the five canonical plans. The script scripts/check_pricing_constitution.py compares those values against the initial pricing migration and other canonical plan sources.

The fallback is useful for presentation resilience, but any price change must update the source-of-truth migration/catalogue and fallback together, or eliminate price-bearing fallback values where that can be done without breaking checkout safety. The browser fallback must never become the payable amount.

### P0 — Nigeria FX conversion is not automatically enforced by the current catalogue

The code currently stores NGN and USD price values in separate catalogue columns. The checkout resolvers read their respective currency-specific amounts. The Paystack catalogue sync reads NGN founding columns for NGN and USD columns for USD.

Therefore, the agreed ₦1,500/USD policy is not implemented merely by setting USD values. The NGN catalogue values must be deliberately reconciled to the approved USD reference multiplied by ₦1,500, with approved rounding, tax treatment, and effective-date behavior. Do not use browser-side FX conversion.

### P0 — USD checkout and provider catalogue are separately configured

paddle-checkout reads USD founding/future price columns and checks that the configured Paddle price ID has exactly the same amount and USD currency. Any USD catalogue change therefore requires provider price mapping reconciliation and a controlled sync/update process. Do not change the catalogue without knowing which Paddle prices are active and what existing subscriptions renew against.

### P0 — Annual prices remain unresolved

The existing yearly values are seeded as ten times monthly in both currencies. The user has not yet approved the annual .99 convention or the annual pricing strategy. Preserve current values until an explicit commercial decision is recorded. Do not automatically infer annual prices from monthly prices.

### P1 — Discounts are policy-described but not yet confirmed as an implemented governed subsystem

The Commercial Constitution specifies discount identity, eligibility, validity, stacking, duration and audit requirements. This source audit did not find a dedicated discount/coupon schema or workflow from the targeted code search. Broader migration/schema inspection is required before concluding that no equivalent implementation exists.

### P1 — Tax and display consistency require end-to-end verification

subscription-management adds 7.5% tax to NGN checkout totals. Pricing and Premium presentation also contain tax-related calculations. Verify whether displayed prices are tax-exclusive, how VAT is labelled, and that quote, checkout, provider amount, invoice, payment ledger, subscription renewal, refund, and analytics all use the same tax basis. Do not change tax behavior as part of repricing without tax review.

### P1 — Provider and currency routing needs end-to-end regression

src/lib/payments.ts routes NGN to Paystack and USD to Paddle. Premium.tsx describes this split. The NGN subscription-management path resolves the NGN amount and Paystack plan mapping; paddle-checkout validates the Paddle USD price. Regression tests must cover the complete currency/provider path for both monthly and yearly purchases.

## 4. Live read-only findings (production project)

A read-only inspection was performed against the active production Supabase project. No writes were issued.

### 4.1 Live Avenize subscription catalogue

The live pricing_tiers rows currently match the legacy founding values in the source migrations:
- Starter: NGN ₦15,000 / USD $19.00 monthly.
- Team: NGN ₦48,000 / USD $59.00 monthly.
- Business: NGN ₦112,000 / USD $149.00 monthly.
- Pro: NGN ₦186,000 / USD $299.00 monthly.
- Scale: NGN ₦380,000 / USD $699.00 monthly.

The yearly catalogue also remains at the legacy seeded values. USD founding/future columns are populated. The agreed .99 monthly proposals and the ₦1,500/USD Nigeria conversion have not been applied to the live catalogue. Existing future-price values are also populated and must be included in the migration impact review.

### 4.2 Existing commercial pricing objects

The live database already contains commercial_products, commercial_prices, and business_product_entitlements from the commercial marketplace/add-on foundation. It currently has four commercial product definitions and seven commercial price rows. This is not a tenant-owned product/service price book: commercial_prices has no business_id column and is used for global platform add-ons/usage products.

The live database also contains the existing quotes table, currently with zero rows at inspection time. Its schema includes business_id and line-item/totals fields. This is an existing quote capability, not proof of a complete customer price-list and discount-management workflow.

No module_status entry matching pricing or revenue was found in the live module register. The module tier registry currently contains 26 rows. A new customer-facing Pricing Management module must therefore be registered through the canonical module readiness/entitlement system and start not-ready.

### 4.3 Live access-policy observations

- pricing_tiers has public/anonymous and authenticated read policies; its write authority remains outside normal customer access.
- paystack_plan_mappings has a restrictive deny-direct-access policy for anon/authenticated.
- commercial_prices has an authenticated read policy gated by the linked commercial product being public or sellable; no direct customer write policy was found in the inspected policies.
- quotes has a business membership-scoped manage policy.

These observations are not a complete security certification. The exact functions, grants, triggers, staff-active checks, and cross-tenant behavior still require targeted tests.

### 4.4 Discount subsystem search

The live public schema search did not find a table named for discounts or coupons, nor a public function with discount/coupon naming. This is evidence that a dedicated discount subsystem was not found in the inspected public schema, not proof that no equivalent capability exists in another schema or service.

### 4.5 Provider mapping and subscription snapshot state

A read-only aggregate inspection found no rows in paystack_plan_mappings and no rows in business_subscriptions at inspection time. payment_transactions contained failed NGN Paystack attempts only (one Business and thirty Starter); no successful or pending transaction rows were returned by the grouped query.

Implications:
- Provider recurring-plan mappings are not currently populated in the inspected production database. The catalog-sync function must not be run until the final catalogue values and provider plan strategy are approved.
- No existing business_subscriptions price-lock snapshots were present to preserve at that moment, but this does not remove the need to implement and test price-lock behavior before future repricing.
- Failed payment attempts remain part of the audit history; do not delete or rewrite them as part of catalogue work.
- Paddle provider price IDs are configured through server environment variables and were not read or exposed during this audit. Their actual values and active status require a secure configuration check without revealing secrets.

### 4.6 Existing governance and reusable commercial infrastructure

The live schema confirms these objects exist: governance_audit_log, platform_admin_audit_logs, commercial_products, commercial_prices, business_product_entitlements, quotes, module_plan_tiers, and module_status.

The live function inventory confirms:
- is_riverways_admin(p_user_id uuid) exists as SECURITY DEFINER.
- is_platform_admin() exists as SECURITY DEFINER.
- can_access_module(p_business_id uuid, p_module_key text) exists as SECURITY DEFINER.
- get_pricing_tiers() exists as SECURITY DEFINER.
- plan_price_usd_cents(p_plan_code text, p_billing_cycle text) exists as SECURITY DEFINER.
- plan_price_cents(p_plan_code text, p_billing_cycle text) exists but is not SECURITY DEFINER.

Implementation consequence: do not create another platform-admin identity mechanism or a new generic audit log. Reuse the established River Ways admin guard and platform audit/governance contracts after reviewing their exact grants and function bodies. New commercial events should be appended through a trusted server-side path and must not grant direct client DML on append-only audit tables.

The commercial marketplace schema already supports global add-on price records and business-level product entitlements with locked amounts, provider references, and lifecycle timestamps. Reuse it for global Avenize add-ons where the existing model fits. Do not repurpose it as a tenant's own product catalogue: commercial_prices has no business_id and is platform-global.

The quotes table is already business-scoped and contains quote line items, totals, VAT, validity, and status. It does not currently snapshot an immutable price-list/version reference in the inspected schema. Customer Pricing Management should extend the existing quote lifecycle with immutable quote-line snapshots and a separate tenant-owned product/service price book rather than creating a second quote table.

The live module gate already has a canonical can_access_module function. A customer-facing module must be registered in module_plan_tiers and module_status with ready=false until its persistence, RLS, membership checks, UI, quote integration, and end-to-end workflows are verified. Plan placement must be decided in the packaging matrix; do not silently assign a new paid tier.

## 5. Commercial change constraints

The current working monthly proposal is:
- Growth / canonical team: USD $59.99; NGN ₦89,985 at ₦1,500/USD.
- Business / canonical business: USD $149.99; NGN ₦224,985.
- Advanced / canonical pro: USD $299.99; NGN ₦449,985.
- Starter: USD $19.99 and NGN ₦29,985 remain provisional pending separate confirmation.
- Enterprise / canonical scale: custom terms; do not assume the existing $699/$6,990 self-service catalogue should remain or be replaced without commercial decision.

These are proposed values only. No runtime or live catalogue was changed.

Before applying approved prices:
1. confirm Starter monthly value;
2. confirm annual price points and annual discount policy;
3. confirm Enterprise/Scale self-service versus custom-sales treatment;
4. confirm whether NGN prices should be rounded to exact conversion or clean commercial amounts;
5. confirm VAT display/collection treatment with the finance/tax policy;
6. inspect active provider product/price IDs and existing locked subscription amounts;
7. calculate the effect on pending checkouts and issued quotes;
8. write migration and regression tests for catalog, fallback, provider mappings, renewals, and invoices.

## 6. Next implementation sequence

1. Inspect all pricing-related migrations after the initial pricing engine, including any corrective/forward migrations.
2. Inspect every read/write path touching pricing_tiers, Paystack mappings, Paddle price IDs, subscription amount snapshots, discounts, quotes, invoices, and refunds.
3. Query live read-only state to reconcile current schema, catalogue rows, provider mappings, deployed functions, and existing locked subscriptions. Never expose customer personal or payment data in the report.
4. Fix any existing contract drift in an isolated branch, with tests.
5. Implement internal catalogue governance around the existing pricing_tiers source.
6. Only after approval, implement approved catalogue values and synchronize provider prices under a separate controlled release.
7. Implement customer pricing management as a separate tenant-scoped product capability, registered not-ready until its RLS and full journeys are verified.

## 7. Verification status

- Source inspection: performed for the pricing engine migration, USD pricing migration, catalogue RPC migration, Pricing.tsx, Premium.tsx, payments.ts, subscription-management, paddle-checkout, Paystack catalogue sync, and pricing constitution checker.
- Automated tests: not run in this connector-only source audit.
- Isolated database migration test: not run.
- Live catalogue/provider reconciliation: not run in this audit.
- Production changes: none.
- Release status: not ready / not released.


## 8. Targeted live authorization and audit-contract verification (2026-12-30)

A second read-only production inspection verified the following exact contracts:

- `public.is_riverways_admin(p_user_id uuid DEFAULT auth.uid())` is SECURITY DEFINER and returns true only when the supplied/current user has an active row in `platform.riverways_admins`. Its execution is granted to authenticated users and service_role. The function uses a fixed search_path.
- `public.is_platform_admin()` is a separate SECURITY DEFINER check based on the authenticated user's email matching `public.platform_admins.email`. It is not equivalent to River Ways admin membership. Pricing governance must use the River Ways admin guard for internal commercial actions; customer business roles must never substitute for it.
- `public._governance_guard()` is the existing SECURITY DEFINER helper and delegates to `public.is_riverways_admin()`. Its execute privilege is revoked from PUBLIC and anon and granted to authenticated.
- The existing governance engine provides a trusted append path: `public.record_audit(...)` checks `_governance_guard()`, inserts the current `auth.uid()` into `governance_audit_log.actor_id`, and writes action, target, before/after state, result, risk, approval, and verification in one transaction. Use this established path rather than a new audit table or direct client writes.
- `governance_audit_log` has RLS enabled and forced; anon/authenticated direct table privileges are absent and its client policy denies all direct access. The later audit-integrity migration explicitly revokes client INSERT/UPDATE/DELETE/TRUNCATE and forces RLS on audit evidence.
- `platform_admin_audit_logs` is also RLS-enabled and forced. Authenticated clients have SELECT privilege, filtered by `is_platform_admin()`; they do not have INSERT/UPDATE/DELETE. It is not the appropriate direct write target for this workflow.
- `pricing_tiers` has RLS enabled but not forced. Authenticated currently has SELECT/INSERT/UPDATE/DELETE table privileges, while the visible policies are SELECT-only. The workflow must not assume RLS policy absence is equivalent to privilege absence; new governed writes should be mediated by the trusted RPC and direct table mutation should be revoked from API roles as part of the migration, subject to regression review of existing service callers.
- No triggers were returned for `governance_audit_log`, `platform_admin_audit_logs`, or `pricing_tiers` in the live trigger inventory.

### Implementation consequence

The first implementation slice should add only an internal price-change proposal and independent approval lifecycle. It must not publish to `pricing_tiers`, synchronize Paystack/Paddle, alter subscriptions, or change customer renewals. The RPC should use `_governance_guard()`, derive proposer/approver from `auth.uid()` (never accept actor IDs from the client), reject self-approval, lock the proposal row during decisions, and append each transition through the existing `record_audit` path in the same database transaction. Publication remains a separate later capability requiring explicit approved price-policy inputs and provider/renewal impact checks.

### Verification limits

- Production checks above were read-only catalog, privilege, policy, and function-definition queries.
- No production data or schema was changed.
- The local Supabase CLI is not installed in the available execution environment; therefore the required `supabase migration new` workflow and isolated migration application have not yet been run. Do not claim a migration has been generated, applied, or tested until that environment prerequisite is resolved.


## 9. First runtime implementation slice — price proposal and independent approval

**Migration authored:** `supabase/migrations/20261230130000_pricing_change_approval_workflow.sql`  
**Implementation commit:** `b7e93a9d9d54472ce4b4277556466f03383a2cde`

The migration adds an internal-only `pricing_change_proposals` queue and three River Ways-admin RPCs:

- `propose_pricing_change`: snapshots the active runtime catalogue amount for canonical plan/currency/cycle, requires a positive proposed minor-unit amount and substantive rationale, and records the proposal through existing `public.record_audit(...)`.
- `decide_pricing_change`: locks the proposal, rejects self-approval, permits only approve/reject, requires a substantive decision reason, and on approval rechecks the active catalogue amount under lock to reject stale proposals. It records the decision through the same audit writer.
- `list_pricing_change_proposals`: returns a bounded list only after checking the current authenticated user against `is_riverways_admin(auth.uid())`.

Security properties authored:
- RLS enabled and forced; no direct table access granted to anon/authenticated.
- All RPCs are SECURITY DEFINER with a fixed search_path and explicit River Ways administrator checks.
- Proposer and decision-maker are derived from `auth.uid()`; no client-supplied actor IDs.
- One pending proposal per plan/currency/billing-cycle combination.
- Proposal creation and decision audit records are written in the same transaction as the corresponding state transition.
- The migration does not update `pricing_tiers`, subscriptions, checkout, Paystack, Paddle, provider mappings, or renewal data. Approval means approved-for-future-publication only; it is not publication.

### Source-level review performed
The committed migration was fetched back from the branch and checked for the River Ways guard, existing audit writer, independent approver condition, proposal row lock, stale-price check, forced RLS, direct client DML revocation, exactly two audit calls, and absence of catalogue/provider mutations. All 11 source-contract checks passed.

### Not yet verified
- This is source-level contract inspection, not SQL execution or database test evidence.
- The Supabase CLI is unavailable in the current execution environment.
- No isolated Supabase development branch was created; this avoids potentially billable branch compute without cost confirmation.
- The migration has **not** been applied to production or any database.
- SQL syntax, migration-chain compatibility, grants under actual migration ownership, RPC behavior under authenticated sessions, concurrent proposal/approval behavior, and RLS negative tests remain pending.
- No current-head CI result is claimed.

**Disposition:** First proposal/approval implementation is committed to the draft PR for review. Keep it unmerged and unapplied until isolated database validation and exact-head security tests pass. Price publication, catalogue write-permission remediation, and provider synchronization remain separate follow-on work.


## 10. Canonical resolver alignment correction (2026-12-30)

A follow-up comparison of the candidate migration against the deployed production function definitions found that the initial proposal/approval migration duplicated the NGN founding/future-price CASE expression. That expression did not exactly match `public.plan_price_cents(...)` when a founding period had ended but a future amount was NULL: the deployed resolver falls back to its canonical fallback catalogue, while the duplicated CASE could select the founding amount.

Corrected in commit `7b09aba409353e040cc1d315d64ada337eed134d`:

- Both proposal creation and approval now lock the sellable `pricing_tiers` row, then call the exact deployed `plan_price_cents(plan_code, billing_cycle)` or `plan_price_usd_cents(plan_code, billing_cycle)` resolver.
- This removes the duplicated price-resolution logic and makes the proposal snapshot/stale check follow checkout's canonical runtime price behavior.
- Added explicit NULL validation for currency, billing cycle, and decision values.
- The migration remains candidate-only. No production migration or price catalogue was changed.

Validation performed: the updated file was fetched back from GitHub and checked for both canonical resolver calls, row locking, removal of duplicated founding/future CASE logic, and explicit NULL decision validation. These are source-level checks only; SQL execution, isolated database tests, and exact-head CI remain pending.


## 11. USD resolver and catalogue write-boundary correction (2026-12-30)

A targeted live Edge Function and source audit established that the actual browser route is NGN → Paystack and USD → Paddle. The USD paths had drifted:

- Public pricing display (`get_pricing_tiers()`) and live `paddle-checkout` use the USD founding/future columns.
- `plan_price_usd_cents()`, used by the Paystack checkout/reconciliation path, read only the legacy `usd_monthly_cents` / `usd_yearly_cents` columns.
- `paystack-plan-catalog-sync` read the founding NGN amounts and legacy USD amounts directly, rather than the active runtime resolver values.

The live catalogue currently has matching founding USD values in the two column families, but future USD values differ. This was a latent future-period checkout/provider-mapping mismatch, not a current catalogue price change.

Candidate correction in the existing draft PR:

1. The candidate migration replaces `plan_price_usd_cents()` with the same founding/future selection rule used by the public USD catalogue, preserves its positive-price validation, and grants the RPC to authenticated and service_role while keeping it unavailable to anon/PUBLIC.
2. `paddle-checkout` now resolves USD through `plan_price_usd_cents()` instead of maintaining a second copy of the founding/future CASE expression.
3. `paystack-plan-catalog-sync` now calls the canonical NGN/USD resolvers for each plan/cycle rather than reading founding/current columns directly. This prevents the provider plan mapping process from freezing an expired founding amount.
4. The proposal/approval RPC uses those same canonical NGN/USD resolvers under a locked catalogue row.
5. Added source-contract regression tests for Paddle resolver usage and Paystack catalogue sync resolver usage.

The same audit confirmed that `pricing_tiers` has only public-read and authenticated-read RLS policies, but authenticated still held table-level INSERT/UPDATE/DELETE privileges. Targeted repository searches found no direct authenticated insert/update/upsert callers, the inspected live SQL functions contained no pricing catalogue writer, and the live trigger inventory returned no pricing_tiers triggers. The candidate migration therefore revokes INSERT/UPDATE/DELETE/TRUNCATE from PUBLIC, anon, and authenticated while preserving SELECT and service_role access. This is a candidate change only and still requires regression validation.

### Candidate source-level checks

The updated files were fetched back from the PR branch and passed 15 targeted assertions covering:
- USD resolver uses founding/future columns and grants service_role.
- Proposal creation/approval use canonical NGN/USD resolver calls under row locks.
- Paddle checkout calls the USD resolver and no longer reads USD price columns directly.
- Paystack plan sync calls both currency resolvers and no longer duplicates price-column selection.
- Regression tests cover both provider paths, USD founding/future resolver alignment, and the pricing_tiers client-write privilege boundary.
- Independent approval, stale-price protection, forced RLS, and no catalogue publication in the proposal workflow remain present.

These are source-level assertions, not test-suite execution. The added Vitest tests have not yet been run locally; current-head GitHub Actions results must be checked before certification. No Edge Function has been deployed, no provider catalogue sync has been invoked, and no live database privilege or function change has been applied. The production migration inventory remains unchanged at `20261225210000`.


## 12. Proposal concurrency lock-order correction (2026-12-30)

A concurrency review found a potential deadlock in the first decision-RPC draft. Proposal creation locks the catalogue row before inserting into the one-pending-proposal unique index. The initial decision path locked the proposal row before locking the catalogue row. Under overlapping proposal creation and approval, those opposite lock orders could wait on each other.

Corrected in commit `e62011756be1a796066664409292f6f813c78519`:

- Both proposal creation and decisions now establish the same lock order: `pricing_tiers` first, then `pricing_change_proposals`.
- Decision first reads the immutable proposal plan code without locking, locks the corresponding catalogue row, then locks and re-reads the proposal row `FOR UPDATE`.
- The approved-price stale check reuses the already-held catalogue lock and the canonical resolver.
- Added a source-contract regression test that checks catalogue-before-proposal lock ordering.

The updated migration, test, and audit file were fetched back from the PR branch. Source-level checks now include the lock-order implementation and regression test. No concurrent database test has run; the fix remains a candidate until tested under actual concurrent sessions in an isolated database.


## 13. CI baseline findings and workflow repair (2026-12-30)

The PR workflow was inspected from GitHub Actions logs rather than treating missing statuses as a pass.

- On the first full PR run for commit `5e5f6eb30440ce7d9705e2c8b1a3983e36409327`, the Avenize Brand Constitution job failed because `scripts/check_brand_constitution.py` still requires the retired `The Avenue for Business` line in `index.html`. The user's approved public tagline is `Your business, in clear view.`; the old gate is therefore a stale repository policy and must be corrected in a separately scoped brand/deployment-constitution change. This pricing PR deliberately does not smuggle in a brand or deployment rework.
- Dependency Review failed before evaluating dependencies because `.github/workflows/dependency-review.yml` supplied invalid license identifiers/delimiters (`GPL-2.0;GPL-3.0`). Candidate workflow fix in commit `97806d26a09434dbb58c47eda95f88143b78c44e` replaces them with explicit SPDX identifiers in the action's comma-separated format: `GPL-2.0-only, GPL-2.0-or-later, GPL-3.0-only, GPL-3.0-or-later`. The fix is not yet certified by a rerun.
- On that run, Agent Harness, Capability Foundation, Lint, and Session Lifecycle Contract completed successfully. Unit Tests, UX tests, and CodeQL were still running when inspected. Several other jobs were cancelled as newer commits superseded the run. No overall CI pass is claimed.
- The Supabase branch inventory shows only the default `main` branch, whose preview project is active but branch status reports `MIGRATIONS_FAILED`. The migration history endpoint reports the last applied migration as `20261225210000`; the candidate `20261230130000` is absent. This pre-existing database branch state is another reason not to use it as a validation target or apply the candidate there.

The pricing candidate remains unmerged. Exact-head CI and isolated SQL/RLS/concurrency validation remain mandatory.


## 14. Live USD catalogue consistency confirmation (read-only)

A fresh read-only query of all five sellable canonical plans confirmed:

- Legacy `usd_monthly_cents` and `usd_yearly_cents` currently equal their respective `usd_founding_monthly_cents` and `usd_founding_yearly_cents` values for Starter, Team, Business, Pro, and Scale.
- Future USD values are configured separately for all five plans.
- `founding_period_ends_at` is NULL for all five rows, so the deployed resolver currently remains on founding amounts; no future-price activation is occurring from a configured end timestamp at this time.
- Therefore the resolver divergence identified earlier is a latent future-period defect, not evidence of a current customer-facing USD amount mismatch. No price fields were modified by this query.

This confirms the proposed canonical resolver should use the founding/future columns, while the exact live behavior remains governed by the currently NULL founding-period end timestamp.


## 15. Public tagline gate correction (2026-12-30)

The Brand Constitution run exposed a single reported identity violation: the gate required the retired `The Avenue for Business` phrase in `index.html`. This contradicted the approved public tagline.

Candidate correction:
- `scripts/check_brand_constitution.py` now asserts `Your business, in clear view.` and reports that as the public brand line.
- `index.html` title, description, Open Graph/Twitter metadata, organization slogan, and keywords now use the approved tagline and remove the retired phrase.
- This is a narrow copy/metadata and gate correction only. It does not alter app styling, fonts, deployment routing, or Vercel/Cloudflare configuration.
- The existing gate still encodes older neutral-first/Hanken/Cloudflare/Vercel-disabled policy. That broader brand and deployment constitution remains a separate correction; do not treat the current script as proof that the full current brand constitution or Vercel release path is aligned.

The files were updated in commits `f1c3f99de4e6d7e3b4cb0c9d56824beaa99dc633` and `84de0a04e03948dd1a5c752fde90d5801df96914`. The exact-head CI run must verify the gate correction; no pass is claimed yet.
