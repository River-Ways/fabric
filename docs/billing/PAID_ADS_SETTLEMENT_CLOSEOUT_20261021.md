# Avenize paid-acquisition payment closeout — 2026-10-21

**Decision: BLOCKED / NO-GO. This is a draft change set, not production certification.**

## Scope implemented in this branch

1. Database indexes prevent duplicate Paystack reference settlements in `payments` and `subscription_payments` (`20261021000500`).
2. A service-role-only `settle_verified_paystack_payment` PostgreSQL RPC locks the payment ledger row and commits payment ledger, subscription, entitlement triggers, subscription receipt, invoice allocation and accounting atomically (`20261021001500`). The ledger switches to `success` **last**. Any exception rolls back the entire RPC transaction.
3. The webhook, authenticated payment return and owner/admin reconciliation call the same settlement RPC with strictly verified Paystack reference, requested amount, gross amount, currency and provider status. External payment link reconciliation creates a **pending** ledger first and supports safe retry, not pre-success insertion.
4. Manual invoice payment and invoice reconciliation RPCs now use actual production table constraints rather than invalid `receive` type / `partially_paid` status (`20261021002500`).
5. Source contracts and unit/local database tests added; no live data or production deployment changed.

## Follow-up hardening and executable test wiring

- The provider-verified reference must exactly match the original ledger reference for **all** terminal statuses, not only successful payments.
- Suspended staff (`is_active=false`) cannot use customer payment return verification or owner/admin reconciliation, even if `active=true`.
- A replay of an old ledger in `success` state checks that accounting and (for subscriptions) receipt/subscription records really exist. A missing side effect raises an error requiring reconciliation rather than returning a false-success response.
- Older successful subscription callbacks no longer overwrite a newer paid plan; over-crediting an invoice is rejected.
- `tests/frontend/lib/paystackVerificationState.test.ts` was moved to the actual Vitest discovery path; `tests/frontend/lib/paystackSettlement.test.ts` is also discovered.
- The canonical `.github/workflows/ci.yml` Postgres job now invokes the reversible `07_paystack_atomic_settlement.sql` and `08_invoice_payment_constraint_alignment.sql` suites. The first includes a deliberate accounting trigger exception to assert full transaction rollback.
- The ads gate now requires independent **Paystack NGN** and **Paddle USD** proof when the campaign targets both currencies. A legitimately regional-only campaign must explicitly scope `ADS_TARGET_CURRENCIES=NGN`; this does **not** authorize marketing to other regions/currencies.
- Local source-only inspection confirms provider argument assertions and JS syntax. These do not substitute for full Vitest, Deno, database or production evidence.

## Newly verified production observability blocker

Read-only Supabase inspection found `public.platform_error_events` contains **zero** records, and `public.log_platform_error(text,text,text,text,uuid,text,uuid)` is **not executable** by `authenticated`. The production table `platform_error_ingest_limits` is absent. This explains why browser `ErrorBoundary` errors (including the reported CRM reference ID) may not reach the platform operations feed. It is **not** evidence the CRM fault has been diagnosed or fixed.

The safe caller-scoped, rate-limited fix **already exists on main** as `supabase/migrations/20261014152000_platform_error_ingest_reconciliation.sql`, alongside `tests/database/20_platform_error_ingest_scope.sql`, but the live database migration ledger has no `20261014152000` record. Do **not** merely GRANT EXECUTE on the old unchecked SECURITY DEFINER function: that would expose incident ingest to spoofed reports. Deploy the checked migration only after verified backup, fresh-db test and release approval.

The new read-only `tests/database/09_ads_live_readiness_readonly.sql` ran against production: it returned false for the rate-limit table, browser ingest permission, atomic payment RPC, Paystack unique indexes, and the relevant pending migration records. It confirmed authenticated users still lack direct `INSERT` on the platform error table, which is the safe boundary to preserve.

The `scripts/ads-readiness-gate.mjs` checker now requires a real production-host PostgreSQL read-only probe (using separately scoped `ADS_PRODUCTION_PG*` credentials), together with successful GitHub CI and currency-specific payment proof. Its automated status must never be mistaken for human sign-off.

## Read-only production preflight obtained

- Paystack `payment_transactions`: **31 failed, 0 pending, 0 processing, 0 success** (historical E2E and abandoned transactions must not be promoted).
- Duplicate provider-reference groups: **0** in either accounting settlement table.
- The existing `payments` idempotency-key unique index exists, but unique Paystack provider-reference indexes are not yet deployed.
- Supabase security advisor: 12 anonymous SECURITY DEFINER callable findings, 323 authenticated function findings, and leaked-password-protection warning. These are lint findings, **not** an independently demonstrated exploit; token-based public endpoints must be reviewed, not blanket revoked.
- GitHub Actions for the PR commit failed without steps executing; test success is **not** established. A run with zero steps is not code test evidence.
- Live `paystack-webhook`, `paystack-verify`, and `paystack-reconcile` deployments predate the atomic-settlement branch.

## Required release sequence (no skipping)

1. **Backup and recovery:** obtain a verified restorable Supabase Postgres backup, with restore rehearsal outside production. No schema or payment writes before this condition is met. Do not pay for an upgrade without owner approval.
2. **Runner and migration rehearsal:** restore CI runner capacity or a trusted equivalent and run fresh migration-chain verification, including local-only `tests/database/07_paystack_atomic_settlement.sql` and `08_invoice_payment_constraint_alignment.sql`. Both SQL fixture suites require local/test database, **never live production**. Run unit tests, typecheck and the payment entrypoint security gate. Check PG15 and production PG17 compatibility.
3. **Adversarial payment cases:** valid customer-paid fee; invalid signed event; unknown reference; provider API timeout/503; reference/amount/currency mismatch; simultaneous webhook/browser callbacks; duplicate webhook delivery; database write failure rollback; invoice part/full allocation; subscription replays; failed/refunded terminal state; business and service-role access isolation.
4. **Schema deployment:** after approval and rehearsal, apply migrations `20261021000500`, `20261021001500`, `20261021002500` in filename order. Assert RPC privileges: `anon` and `authenticated` lack EXECUTE; `service_role` has it. Verify uniqueness indexes and functions.
5. **Edge deployment:** deploy the three updated Supabase functions `paystack-webhook`, `paystack-verify`, `paystack-reconcile` together against the migrated DB. Keep webhook public only behind verified HMAC and authenticated return/reconcile functions protected. Verify deployment SHA/config and Paystack verification API behavior. The Cloudflare Worker remains the **only** web production host; do not use Vercel.
6. **Payment proof:** run a real, authorized, controlled Paystack payment through canonical `subscription-management` checkout and return URL. Confirm provider success, ledger success, one receipt, one accounting payment, active subscription and entitlement, attribution metadata and no duplicates on replay. Complete refund/reversal proof separately. Never simulate a successful production payment in the ledger.
7. **Full advertising gate:** execute the repository's `avenize:ads-readiness`, security, usability/UX, accessibility, core functional and production-browser checks with captured GitHub Actions / Cloudflare / Supabase evidence. Resolve open P0/P1 issues, review platform administration access-recovery scenarios and recheck privacy/security controls. Certify only after **every** mandatory gate passes.

## Safe rollback/recovery

- Edge handlers depend on the new atomic RPC. **Do not deploy the handlers before the database function**, or verification will safely fail with a retryable response.
- A failed atomic RPC rolls back all dependent settlement writes; verify transaction status and logs before replay.
- If an already successful historical ledger is found with missing accounting side effects, do **not** toggle it to pending/failed or manually double-credit; reconcile against Paystack and accounting first.
- Roll back edge versions only from a rehearsed plan. Removing uniqueness/atomic database protections merely to avoid a failing deployment reopens duplicate-payment risk.

**Certification evidence absent today:** real successful production Paystack transaction; verified backup and restore; successful runnable CI; full staging concurrency and schema tests; approved release and Cloudflare/browser proof. Therefore paid advertising is NOT certified.
