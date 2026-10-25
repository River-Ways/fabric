# Avenize — Pre-Ads Release Readiness Report

**Date:** 2026-10-23
**Decision:** **NO-GO — not certified for paid ads**
**Prepared by:** engineering agent, on behalf of the owner

The real-money Paystack transaction was **not** attempted. Two independent
payment blockers are unfixed in production, and the production change package is
not yet reviewable. Both conditions must clear before a live charge is authorized.

---

## 1. Candidate identity

| Field | Value |
|---|---|
| Branch | `fix/pre-ads-strict-tenant-authorization-20261023` (PR #604, draft) |
| Commit | `b4319bf0bf0d70286c398f3ec705e595e18f1e98` |
| Tree | `d75c439fa2ebf91d26232e302e0a5b41848f94d7` |
| Migrations | 496 |
| Migration-plan hash | `bca08c3e0fe3122e79dd496052e2e393b81303c050bd88f5d8e2df03ac8fe24f` |
| Production-equivalent rehearsal DB | tables 537, functions 655, triggers 265, unique indexes 719 — all matching production |

The plan hash is `sha256` over every file under `supabase/migrations/` in sorted
order. It changes if any migration changes, so it identifies the exact reviewed
set. Recompute with:

```bash
find supabase/migrations -name '*.sql' | sort | xargs cat | sha256sum
```

---

## 2. Decision summary

| Area | Status | Evidence |
|---|---|---|
| Reconciled candidate published | **PASS** | commit above, pushed to PR #604 |
| Required CI checks executed | **BLOCKED** | no runner allocated; `runner_id=0`, `steps=0` |
| Local database verification | **PASS** | chain 496/496; 31/31 CI suites |
| Production convergence | **FAIL** | settlement function absent; 4 arbiter indexes missing |
| Security and confidentiality | **PASS (local)** | RLS, privilege and tenant suites pass |
| Authentication and onboarding | **PASS (local)** | suite 53, including negative control |
| Core customer functionality | **PASS (local)** | CRM/projects/finance/HR suites pass |
| Non-charge payment verification | **PASS** | suite 47 end-to-end, idempotent replay |
| Upgrade rehearsal | **PARTIAL** | production-equivalent DB built; chain not re-runnable over it |
| One real Paystack payment | **NOT ATTEMPTED** | blocked by the two payment blockers |
| Monitoring and recovery readiness | **NOT ESTABLISHED** | owner-side, not verified |

**Overall: NO-GO.**

---

## 3. The two payment blockers

Both are independent, both are in production, and either one alone prevents a
charge from becoming a subscription. They are why the real payment was not
attempted: charging first would have produced a Paystack receipt and no
entitlement.

### Blocker A — the settlement function does not exist in production

`payment_transactions` holds 31 rows: 30 `abandoned`, 1 `failed`, **0
`success`**. The settlement function `settle_verified_paystack_payment` is absent
from production entirely, so the webhook has nothing to call. This was previously
attributed to a broken function body; that was wrong, and the attribution is
corrected in the probe document.

### Blocker B — four unique indexes the settlement path requires are missing

The settlement function writes three tables with an `ON CONFLICT` target:

| Table | Conflict target |
|---|---|
| `payments` | `(business_id, idempotency_key)` |
| `subscription_payments` | `(provider, provider_payment_id)` |
| `business_subscriptions` | `(business_id)` |

PostgreSQL refuses an `ON CONFLICT` with no matching unique index. It is a
statement parse error, so it fires on the first successful charge and retrying
does not help. Production is missing:

| Table | Columns | Predicate |
|---|---|---|
| `payments` | `(business_id, provider, provider_reference)` | `paystack`, `provider_reference IS NOT NULL` |
| `payments` | `(business_id, provider, provider_reference)` | `paddle`, `provider_reference IS NOT NULL` |
| `subscription_payments` | `(provider, provider_payment_id)` | `paystack`, `provider_payment_id IS NOT NULL` |
| `subscription_payments` | `(provider, provider_payment_id)` | `paddle`, `provider_payment_id IS NOT NULL` |

So **deploying the settlement function alone would still fail.** Both blockers
were reproduced empirically, not inferred from the catalog.

Pinned by `tests/database/55_settlement_path_preconditions.sql`, which executes
the real `ON CONFLICT` statements rather than inspecting `pg_indexes` — a partial
index only arbitrates when its predicate is implied by the statement, and this
schema pairs paystack and paddle indexes that share a column list. The suite
includes a negative control and is read-only, so it can be run against production
to determine readiness.

---

## 4. Additional findings

### P1 — two gamification RPCs are broken on production

`award_xp_with_streak` and `check_achievements` declare `RETURNS TABLE` OUT
parameters that collide with the columns they select, and carry no
`#variable_conflict` directive. Every call aborts with an ambiguity error. The
caller catches and only `console.error`s it, so XP awards and achievement unlocks
fail silently. `award_xp_with_streak` is the atomic replacement for a
read-modify-write that lost XP under concurrency, so the fix regressed the feature
it was meant to repair. Not a launch blocker, but broken on production now.

### P1 — fresh-deploy drift made the CI database disagree with production

`user_learning.module_id` and `module_name` were `NOT NULL` on a freshly built
chain and nullable on production, because two migrations define the table
differently and the repair pass sets `NOT NULL` only when it finds no NULLs. The
app never supplies these columns, so learning-tracking writes failed on a fresh
database and worked on production. This is why the CI chain was not a valid
rehearsal target.

### Production-only objects

72 function names and 47 triggers exist in production and not in the candidate.
The decisive check is that **all 288 RPCs the application and Edge Functions call
resolve against the candidate** — none is missing — so these are superseded or
dead rather than load-bearing. Two need an explicit disposition:

- `post_invoice_to_ledger` is a production **trigger** on `invoices`; the
  candidate defines `avenize_post_invoice_to_ledger` instead. The settlement path
  writes `invoices`, so this must not be dropped by accident.
- `on_business_created_defaults` is a production trigger on `businesses` whose
  function exists in the candidate but is unwired there. Business creation is on
  the signup path.

Two authorization-relevant index differences are recorded in the reconciliation
report: `platform_admins` differs in shape (benign — production keeps its own
shape, and `is_platform_admin()` is identical), and `staff` has a production-only
`UNIQUE (user_id, business_id)` the candidate lacks, which needs a deliberate
decision.

---

## 5. Verification performed

**Database.** Full chain rebuild: `applied=496 failed=0`. The 31 suites that
`ci.yml` runs all pass, including three added by this work:

- `53_signup_without_defaults_trigger.sql` — signup, XP init and learning init
  work with no trigger, with a negative control that recreates the production
  trigger and shows the assertion detects it.
- `58_signup_with_defaults_trigger.sql` — the companion half: signup, XP init and
  learning init work *with* the production trigger present, proving the pre-created
  rows are tolerated rather than duplicated. No migration in the apply set drops the
  trigger, so this is the state a converged production keeps.
- `54_gamification_rpc_ambiguity.sql` — both repaired RPCs exercised end to end,
  with a negative control that strips the directive and shows the call aborts.
- `55_settlement_path_preconditions.sql` — the settlement path's structural
  preconditions, with a negative control, verified to fail on a
  production-shaped database.

Seven suites outside CI fail on pre-existing fixture gaps (no pgTAP for
`01`/`02`/`03`; `audit_logs` FK targets never created in `10`–`13`). They
reference none of the objects changed here.

**Payment path, without charging.** `47_verified_payment_entitlement_journey`
drives settlement → sync trigger → entitlement on the real service-role path and
passes, including idempotent replay. `07_paystack_atomic_settlement` covers
settlement, failure rollback and conflicting accounting replay. Together these
cover the Phase 4 non-charge requirements.

**Rehearsal.** A production-equivalent database was built and verified to exact
structural parity with production (tables 537, functions 655, triggers 265,
unique indexes 719 — all matching). Both blockers reproduce there, confirming it
is a valid test bed. Applying all 496 migrations to it gave `applied=371
failed=125`, dominated by "policy already exists" (68) — idempotency failures
against an existing database rather than new defects, but proof that the chain is
not re-runnable over a populated schema.

---

## 6. The convergence problem that governs deployment

Production records **480** applied versions, all 14-digit timestamps. The
candidate has 325 timestamp-style migrations, and **only 63 appear in production's
ledger**. A further **417 production ledger versions match no candidate file at
all**. The two lineages are almost entirely disjoint by version identity, even
where their effects coincide: `20260903150000_production_contract_reconciliation`
is not in the ledger, yet production has the `platform_admins` table it creates.

The practical consequence: a deployment **cannot** be driven by "apply what
production has not recorded", because that set is not well defined. Convergence
must be planned from actual object state. That is a materially harder operation
than running a migration list, and it is the reason the change package is not yet
reviewable.

---

## 7. What is blocked, and on whom

### Owner: restore CI runner allocation

No workflow has executed on this branch. Every job reports `runner_id=0` with
`steps=0`, including the single-job `runner-probe.yml` dispatched twice
(15:55, 15:56). Per `docs/operations/CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md`,
the cause is upstream of workflow content: GitHub account Actions quota or
billing.

Separately, the self-hosted lane needs checking. It **succeeded** on 2026-10-20
(`runner_id=21`, 13 steps) and today sat queued for over four minutes with
`runner_id=0` before cancellation. That is a different failure — an offline
runner, or one no longer subscribed to `[self-hosted, Windows, X64, avenize-free]`.
The owner should confirm that machine is running before the certification lane is
relied on.

### Owner: authorize read-only production inspection

Read-only inspection was already performed to produce these findings. What
remains is authorization to (a) re-run the read-only probes at deployment time and
(b) treat the resulting plan as reviewed. No writes are requested.

### Owner: authorize the production change package

Not requested yet, because it is not reviewable. It requires a convergence plan
built from object state, a disposition for each production-only trigger class, and
a restoration test. Once those exist, the request will name the target project,
candidate commit, plan hash, migration count, expected changes, backup reference,
maintenance window, rollback plan and maximum acceptable customer impact.

### Owner: authorize the real payment

Not requested. It comes last, after the two blockers are fixed and the deployment
is verified.

---

## 8. Recommended sequence

1. **Owner:** restore GitHub Actions allocation, and check the self-hosted
   Windows runner is online. This unblocks independent CI evidence.
2. **Engineering:** build the convergence plan from object state, with a
   disposition for each production-only trigger and index difference. Rehearse it
   on the production-equivalent database already constructed.
3. **Owner:** authorize the production change package once it is reviewable.
4. **Engineering:** deploy, verify function signatures, permissions, RLS and
   schema convergence, then run production smoke tests — all without a live
   charge.
5. **Owner:** authorize one real Paystack payment of a specific amount, on a
   specific test account, as the final acceptance test.
6. **Engineering:** verify charge → webhook → single settlement → subscription →
   entitlement → dashboard, then issue the release certificate.

Idempotency must be proven by replaying the already-verified event in a
non-production environment, never by a second live charge.

---

## 9. Evidence locations

| Artefact | Path |
|---|---|
| Production probe and findings 1–6 | `docs/certification/PRE_ADS_PRODUCTION_PROBE_2026-10-23.md` |
| Generated reconciliation report | `docs/certification/PRODUCTION_RECONCILIATION_2026-10-23.md` |
| Reproducible reconciliation script | `scripts/reconcile-production-objects.sh` |
| CI runner outage evidence | `docs/operations/CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md` |
| Settlement precondition test | `tests/database/55_settlement_path_preconditions.sql` |
| Payment end-to-end (no charge) | `tests/database/47_verified_payment_entitlement_journey.sql` |
| Atomic settlement suite | `tests/database/07_paystack_atomic_settlement.sql` |
| Signup without trigger | `tests/database/53_signup_without_defaults_trigger.sql` |
| Signup with the production trigger present | `tests/database/58_signup_with_defaults_trigger.sql` |
| Gamification RPC repair | `tests/database/54_gamification_rpc_ambiguity.sql` |

---

## 10. Certificate

**NO-GO.** The following cannot yet be supported by evidence:

- required CI checks passed (no runner allocated);
- production convergence completed (two blockers outstanding);
- one real Paystack payment completed successfully (not attempted, correctly);
- monitoring and recovery readiness confirmed (owner-side).

`YES — CERTIFIED FOR PAID ADS` may be issued only after the two blockers are
fixed, the deployment is verified, and one authorized real payment completes the
full journey charge → webhook → single settlement → subscription → entitlement →
dashboard.
