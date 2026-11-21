# Owner Authorization Package — Avenize Ads Gate / Production Release

**Status:** AWAITING OWNER AUTHORIZATION. Nothing in this document has been executed.
**Date:** 2026-11-09
**Prepared by:** coding agent (OpenHands), on behalf of the repository owner.
**Scope:** the discrete, sensitive operations that stand between the verified
release candidate and a GREEN Ads Gate. Each operation below is authorized
**separately**; approving one does not authorize any other.

---

## 0. The release identity we must preserve

| Item | Value |
|---|---|
| Release candidate (branch head) | `399cf7867f833069de1a9f7ee03f20343b136b5c` |
| Candidate tree | `dd953ef1d5561ad19883e826a08afde63ca2662a` |
| Branch | `closeout/ads-gate-execution-20261109` |
| Pull request | #683 — **open, draft, unmerged** |
| `main` (must stay untouched until authorized) | `f058729da6e6ea8b010dc10d445b887e123dc591` |
| Code-side gates | **PASSED** (59/59 local battery; two independent reviews) |
| Production release | **NO-GO** — pending the authorizations below |

Any commit that alters the candidate changes its SHA and invalidates the review.
This package is therefore kept on a separate docs-only branch
(`docs/owner-authorization-package-20261109`) so `399cf78` remains byte-identical.

---

## 1. What the code-side closeout already proves (no authorization needed)

- `scripts/verify-local-ci.sh --all` → **59 PASS / 0 FAIL / 0 BLOCKED** on `399cf78`
  (typecheck, lint, `security:all`, schema drift, design + UI constitutions,
  governance RELEASE APPROVED, edge functions 21/21, unit 1372/1372, production
  build, migrations 468/468 on a fresh `postgres:15`, all 33 `db:*` RLS /
  tenant-isolation / SECURITY-DEFINER suites, UX gate in chromium + Mobile Safari).
- Two independent reviewer conversations (non-author agents) reproduced the
  pre-fix leaks and confirmed the fixes and the new YAML guard.

These are engineering gates. They are **not** production certification.

---

## 2. The exact migrations this release adds (both unapplied live)

Both files sort **last** in the chain (`zzzz…`), so their definitions and
REVOKEs win over the `998_create_all_missing_tables.sql` blanket grant that
otherwise runs after every timestamped migration.

### M-1 — `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_surface_lockdown.sql`
- **141 lines, 11 statements. Additive only** — no `DROP TABLE`/`DELETE`/`TRUNCATE`.
- Re-declares `booking_page_data` (public booking surface) and **REVOKEs anon**
  table access on `clients`, `appointments`, `businesses`, `services`, `staff`.
- **Risk:** LOW. Closes an anonymous data-exposure path; cannot delete data.
- **Live evidence:** `booking_page_data` currently reported
  `SECURITY_REPAIR_REQUIRED` (absent) — this file is what defines it.

### M-2 — `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql`
- **500 lines, 20 statements. Additive only** — `CREATE OR REPLACE FUNCTION`
  + `REVOKE`/`GRANT`; no destructive DDL.
- Re-declares **20 SECURITY DEFINER RPCs** with an in-body ownership proof
  (`is_business_member` / `assert_staff_in_business` / `assert_business_access`),
  closing cross-tenant BOLA/IDOR and anonymous reads. SECURITY DEFINER bypasses
  RLS, so the guard must live inside each function body.
- **Risk:** LOW-MEDIUM. Behavioural: a legitimate caller who previously relied on
  the unguarded path will now receive `42501`. This is the intended fix; the
  regression suite `tests/database/46_…sql` proves the intended callers still work.
- **Live evidence:** reviewer 1 confirmed live still has unguarded
  `get_account_balance` and no `is_business_member` — i.e. the vulnerability is
  live until this applies.

### Apply mechanism
`scripts/apply_migrations_live.sh` — two-pass, `ON_ERROR_STOP=1`, per-file
`OK`/`FAIL` report to `supabase/migration_apply_report.txt`. Migrations are
idempotent (`CREATE OR REPLACE` / `IF NOT EXISTS`), so a re-run is safe.

---

## 3. Current live drift (measured 2026-11-09, credential-free)

`APP_URL=https://app.avenize.com bash scripts/verify-production.sh`
(self-calibrates the Supabase URL + publishable key from the deployed bundle):

```
Objects checked : 552
OK              : 534
Missing         : 7
Drift           : 1
Unknown         : 10
RESULT: CONTRACT BROKEN  →  Database/RPC FAIL
```

All 7 missing + 1 drift object are **defined in committed migrations** — this is
**deployment drift**, not missing code. Applying the chain clears them.

| Object | Kind | Classification | Defined in |
|---|---|---|---|
| `comment_attachments` | table | AUTO_REPAIR_SAFE | `20261008200000_shadowed_schema_column_repair.sql` |
| `booking_page_data` | function | SECURITY_REPAIR_REQUIRED | **M-1 (this release)** |
| `can_export_business_data` | function | SECURITY_REPAIR_REQUIRED | `20260920…_export_authorization_closure.sql` |
| `demand_funnel` | function | SECURITY_REPAIR_REQUIRED | `zzzaaa_demand_capture.sql` |
| `record_announcement_view` | function | SECURITY_REPAIR_REQUIRED | `20260914190000_harden_mass_assignment…sql` |
| `record_business_capture` | function | SECURITY_REPAIR_REQUIRED | `zzzzzz_capture_emitter.sql` |
| `staff_hr_sensitive` | function | SECURITY_REPAIR_REQUIRED | `zzzzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |
| `save_meeting_decision` | function | **SIGNATURE_DRIFT** | `20260824200000_meeting_lifecycle_compliance.sql` |

**Edge functions:** 35 of 36 DEPLOYED; only `maxkb-knowledge` MISSING.
`export-business-data` returns OPTIONS 405 (no CORS preflight) — flagged for a
separate look, not a blocker for the payment path.

The `Unknown: 10` entries are 9 storage buckets + `staff_visible_birthdays`;
PostgREST cannot confirm buckets by design — not failures.

---

## 4. AUTHORIZATION REQUESTS (approve individually)

### AR-1 — Apply the migration chain to the live database  ⚠️ HIGHEST IMPACT
- **What:** run `scripts/apply_migrations_live.sh` against production Supabase.
- **Why:** clears all 7 missing objects + the 1 drift, and applies **M-1 + M-2**.
  Required for Gate rows 7 and (partly) 14.
- **Prerequisite credential:** `SUPABASE_DB_URL` (Dashboard → Settings → Database
  → Connection string → Direct connection).
- **Blast radius:** schema-wide. Adds objects; re-declares ~20 functions and the
  booking RPC; REVOKEs anon on 5 tables. **No destructive DDL in this release.**
- **Risk:** MEDIUM. The chain is idempotent and rehearsed on `postgres:15`
  (468/468). Residual risk is an unknown live-shape mismatch on objects outside
  this release; the per-file report isolates any failure and the two-pass retry
  resolves ordering.
- **Rollback / recovery:** see §5. Pre-change `pg_dump` + restore drill is
  **mandatory before** this runs.
- **Evidence required after:** `scripts/verify_live_db.sh` exit 0, and
  `verify-production.sh` `Database/RPC PASS` (missing = 0, drift = 0).

### AR-2 — Deploy the `maxkb-knowledge` edge function  (optional for payments)
- **What:** `supabase functions deploy maxkb-knowledge --project-ref kgsgqvatyleetyquffya`.
- **Why:** it is the only undeployed edge function; Gate row 8/9 touch the email
  + webhook functions (already deployed).
- **Prerequisite:** `SUPABASE_ACCESS_TOKEN`.
- **Risk:** LOW. Additive deploy.
- **Authorize only if** `maxkb-knowledge` is intended for this release.

### AR-3 — Payment sandbox verification (run LAST, sandbox/test mode only)
- **What:** `PRODUCTION_E2E_CURRENCY=NGN PRODUCTION_E2E_PLAN=starter node scripts/payment-production-proof.mjs`
  plus `bash scripts/e2e-production.sh`.
- **Why:** Gate rows 11–17 (fresh/returning journey, real test payment, entitlement,
  email, no-payment-never-grants).
- **Prerequisites (separate from AR-1):**
  - `PAYSTACK_SECRET_KEY` — **test-mode** key (`sk_test_…`) for this run
  - `SUPABASE_SERVICE_ROLE_KEY` (for the E2E harness only)
  - `E2E_EMAIL` / `E2E_PASSWORD` — a disposable, confirmed test account
  - `APP_URL=https://app.avenize.com`
- **Hard rule:** synthetic transactions only. **No live charges, refunds, or
  production payment writes** without a second, explicit authorization.
- **Risk:** LOW if test-mode keys are used; the script never fabricates success —
  provider verification + ledger + entitlement must all settle.

### AR-4 — GitHub Actions runner restoration (CI certification)
- **What:** restore runner allocation so required checks can execute.
- **Evidence (allocation-proof):** on `399cf78`, every job reports
  `runner_id=0`, `runner_name=""`, `steps=0`, failure in ~3 s — failure occurs
  **before runner allocation**. Zero allocations across the last 100 runs;
  `/actions/permissions` and billing endpoints return **403**; the self-hosted
  Windows lane is offline (queued 24 h → cancelled).
- **Owner action:** Settings → Billing and plans → confirm the Actions spending
  limit/quota, **or** register an approved self-hosted runner.
- **Alternative accepted certification:** the 59/59 local battery + two
  independent reviews (already recorded). Confirm whether that satisfies your
  CI-certification standard or whether hosted checks are required.

### AR-5 — Cloudflare account security review (operator-only)
- **Current state (measured 2026-11-09):** the previous managed challenge is
  **RESOLVED** — `https://avenize.com/` → **HTTP 200**, no `cf-mitigated` header;
  `https://app.avenize.com/` → 307 → 200. Repo-side config check: **31/31 PASS**.
- **Not verifiable from the repository:** the live account's **WAF rules,
  managed-challenge scope, bot-fight mode, and rate limits**. These live only in
  the Cloudflare dashboard.
- **Owner action:** explicitly confirm in the dashboard whether WAF / managed
  challenges / rate limits are configured as intended against the live account,
  and record the result. (No repository change is required.)

### AR-6 — Merge PR #683 and promote to production
- **What:** mark #683 ready, merge to `main`, deploy.
- **Why:** makes the verified candidate the production release.
- **Preconditions:** AR-1 done and verified; AR-3 green (or explicitly waived);
  independent-review standard confirmed (see §6).
- **Risk:** MEDIUM (a merge is a one-way release event).
- **Authorize separately and last.** No merge, deploy, DNS or route change has
  been performed.

---

## 5. Backup and recovery plan (mandatory before AR-1)

Source: `docs/operations/PRODUCTION_DB_CONVERGENCE_RUNBOOK.md` §1. Recovery
before change.

1. **Back up first.** Direct connection where the pooler is unavailable:
   ```
   pg_dump --format=custom --no-owner --no-acl \
     --file "$BACKUP_DIR/avenize-pre-convergence.dump" "$SUPABASE_DB_URL"
   sha256sum "$BACKUP_DIR/avenize-pre-convergence.dump" \
     > "$BACKUP_DIR/avenize-pre-convergence.dump.sha256"
   sha256sum --check "$BACKUP_DIR/avenize-pre-convergence.dump.sha256"
   pg_restore --list "$BACKUP_DIR/avenize-pre-convergence.dump" > "$BACKUP_DIR/…toc"
   test -s "$BACKUP_DIR/…toc"          # a readable TOC is required
   ```
   A dump that lists is **not** proven restorable — proceed to the drill.
2. **Restore drill into an isolated disposable PostgreSQL 17 database** (empty
   target from `template0`, dedicated restore role, `pg_restore --exit-on-error`).
   Validate expected schemas/tables and key row counts. Record the drill.
3. **Supabase platform PITR** depends on the project plan — confirm in the
   dashboard whether point-in-time recovery is enabled, and record the retention
   window. This is the fastest rollback path if it is available.
4. **Rollback for this release:** the added objects are additive. To undo M-1/M-2
   specifically, restore the pre-change dump (step 2 target → promote), or
   re-declare the prior function bodies. There is no in-place destructive change
   to reverse.
5. **Post-apply verification:** `scripts/verify_live_db.sh` (exit 0) and
   `verify-production.sh` (`Database/RPC PASS`).

---

## 6. Governance: is independent review satisfied?

Two independent OpenHands reviewer conversations (non-author agents) reviewed
the candidate; reviewer 1 returned **APPROVE WITH NITS** and reviewer 2
**CONFIRMED** every fix and negative-tested the new guard.

**This is agent-based independent review, not a human GitHub approval.**
Please confirm which standard applies:
- (a) the two agent reviews satisfy the independent-review requirement, or
- (b) a **formal human GitHub approval on PR #683** is additionally required
  before AR-6.

---

## 7. Decision log (to be completed by the owner)

| AR | Operation | Authorized? (yes/no) | Date | Authorizer | Notes |
|---|---|---|---|---|---|
| AR-1 | Apply migration chain (live DB) | ☐ | | | requires `SUPABASE_DB_URL` + backup drill |
| AR-2 | Deploy `maxkb-knowledge` | ☐ | | | optional |
| AR-3 | Payment sandbox verification | ☐ | | | test-mode keys only; run LAST |
| AR-4 | Restore CI runners / accept alternative | ☐ | | | owner billing or self-hosted runner |
| AR-5 | Cloudflare account security confirmation | ☐ | | | dashboard-only |
| AR-6 | Merge PR #683 + production promotion | ☐ | | | after AR-1 + AR-3 |

**Final Ads Gate verdict** becomes **GREEN** only when Gate rows 1–18 in
`docs/operations/CLIENT_PAYMENT_GATE.md` hold against production with the exact
evidence appended. Until then: **NO-GO**.
