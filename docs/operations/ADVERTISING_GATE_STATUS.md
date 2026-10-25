# Avenize — Advertising Gate Status

**Status:** **NO-GO**
**Assessed:** 2026-10-25 (read-only; 0 production writes)
**Supersedes:** the ads-readiness line in `AVENIZE_PRODUCTION_READINESS.md` (2026-10-13)

The gate is re-derived from live evidence taken today, not from the previous
status line. One prior blocker has genuinely cleared; the blocking one has not.

---

## 1. What changed since the 2026-10-13 assessment

### CLEARED — the public site is reachable again

The Cloudflare managed challenge that made every production route return
`HTTP 403 cf-mitigated: challenge` is **gone**. Measured today:

| Probe | Result |
| --- | --- |
| `https://avenize.com/` | **200**, 0.17s |
| `https://avenize.com/robots.txt` | **200** |
| `https://avenize.com/sitemap.xml` | **200** |
| `https://avenize.com/pricing`, `/features/crm`, `/privacy`, `/terms` | **200** |
| `https://avenize.com/llms.txt`, `/security.txt` | **200** |
| `https://app.avenize.com/` | 307 → `https://app.avenize.com/app` (correct app-host behaviour) |

Real security headers are present, not a challenge page: `content-security-policy`
(no `unsafe-eval`), `strict-transport-security: max-age=63072000; includeSubDomains`,
`server: cloudflare`.

This matters because the previous assessment recorded
`Production HTTP ... BLOCKED_EXTERNAL` and `Authenticated E2E ... UNVERIFIED`.
Public HTTP verification is no longer blocked, and the live verifier now runs to
completion instead of stopping at the challenge boundary.

### NOT CLEARED — production database convergence (CL-12)

`bash scripts/verify-production.sh` (read-only, `APP_URL=https://app.avenize.com`):

```text
Checks passed: 43 | Checks failed: 2 | Not confirmable: 1
RESULT: NOT READY (2 failing checks)
```

| Check | Result | Cause |
| --- | --- | --- |
| Auth, Client workflow, Ops intelligence, Payments, Email, Platform functions, Frontend | **43 PASS** | — |
| Database/RPC | **FAIL** | contract broken — see below |
| Database columns | **FAIL** | needs `SUPABASE_SERVICE_ROLE_KEY`; not schema drift |
| Confidentiality posture | **WARN** | same missing key |

The contract report (`supabase/contract/verification_report.json`) is now
measurable rather than blocked:

```text
ok: 529   missing: 18   drift: 1   unknown: 10
edge_functions_missing: ["maxkb-knowledge"]
edge_functions_preflight_failed: ["export-business-data"]
```

**All 18 missing objects and the 1 drift are deployment drift** — every one is
defined in a committed migration dated 2026-10-08 or later, which the live
database has not had applied. None is a code defect:

- `comment_attachments` (table, `20261008200000_shadowed_schema_column_repair.sql`)
- `settle_verified_paystack_payment`, `settle_verified_paddle_subscription`,
  `apply_verified_paddle_lifecycle` (atomic settlement)
- `post_goods_receipt`, `save_draft_purchase_order` (atomic procurement writes)
- `can_export_business_data`, `can_export_scoped_data` (export authorization)
- `my_security_events`, `staff_hr_sensitive`, `demand_funnel`,
  `record_business_capture`, `record_announcement_view`, `reconcile_email_campaign`,
  `get_public_booking_availability`, `get_public_booking_context`,
  `deactivate_org_unit`, `account_deletion_cron_authorized`
- **drift:** `save_meeting_decision` — `SIGNATURE_DRIFT`, live is the older
  overload (the known CL-46 case)

The fix for all of these is the reviewed apply set, not new code. The exact
procedure and its stop conditions are in
[`OWNER_ACTION_SHEET_2026-10-16.md`](OWNER_ACTION_SHEET_2026-10-16.md) Track A.

### NOT CLEARED — CI cannot allocate a runner (CL-64)

Every job of every workflow fails with `runner_name: ""`, `steps: 0` — failure
**before runner allocation**. 0 of the last 100 runs succeeded. This is
account-level and no workflow edit can fix it. Local verification is green
(see §3), but the PR check state is not a code signal right now.

---

## 2. Why the gate is still NO-GO

The mandate's gate is explicit: advertising is NO-GO while any unresolved P0/P1
issue can materially compromise security, data integrity, authentication, core
product use, payment correctness or production reliability.

Two such items remain unresolved against production:

1. **P1 — production schema/RPC drift (CL-12).** 18 objects and 1 signature the
   frontend and edge functions depend on are absent or stale live. Several are
   **payment settlement** (`settle_verified_paystack_payment`) and **export
   authorization** (`can_export_business_data`) functions. Paid acquisition
   would drive customers into journeys whose backend objects are not deployed.
   This is the single blocking item.

2. **P1 — no authenticated end-to-end proof.** A successful test build does not
   prove a customer can sign in, pay, receive the correct subscription and return
   to the right place. That journey has not been executed against production, and
   cannot be completed until (1) is resolved (the settlement function is missing)
   and `SUPABASE_SERVICE_ROLE_KEY` is available for the column/confidentiality
   probes.

Everything else on the public surface now verifies: 43 live checks pass,
including Payments edge functions (`subscription-management` 200,
`paystack-webhook` 204, `paystack-verify` 204, retired `subscription-checkout`
correctly an inert 410), Email (`email-service` 200, `resend-webhook` 204) and
the SPA shell.

---

## 3. What is verified locally (not deployed)

At `fix/issue-614-convergence-provenance` head `69d14788`, using the repository's
zero-cost local route:

| Gate | Result |
| --- | --- |
| `npx tsc -b --noEmit` | rc=0 |
| `npx vitest run` | **1668 / 1668** (190 files) |
| `npm run build` | rc=0 |
| `python3 -m unittest discover -s tests` | **78 / 78** |
| `scripts/test_convergence_guards.sh` | **46 / 0** |
| `scripts/verify_convergence_reproducible.py` | REPRODUCIBLE |
| `scripts/test_convergence_provenance_controls.py` | **PASS=8 FAIL=0** |
| `npm run avenize:governance` | **RELEASE APPROVED**, 100% (26/26), **P0–P4 = 0** |

This is **Implemented** and **Passed**, not **Deployed**. The #622 trigger fix
(CL-63) is in that set: the `convergence-plan-guards` job now appears in the PR's
run list where it previously reported `total_count = 0`.

---

## 4. Exact action to clear the gate

1. **Establish `SUPABASE_DB_URL`** in the operator's secret environment (never in
   chat/PR/logs).
2. **Verify a restorable backup** — restore it, do not just take it.
3. **Run the reviewed procedure** (`OWNER_ACTION_SHEET` Track A A3):
   `plan_migration_convergence.py` → `approve_convergence_plan.py --check` →
   `apply_convergence_plan.sh --dry-run` → apply with `BACKUP_CONFIRMED=yes`.
4. **Re-verify:** `bash scripts/verify_live_db.sh` and
   `APP_URL=https://app.avenize.com bash scripts/verify-production.sh` must print
   `PRODUCTION READY` (0 failing checks).
5. **Provide `SUPABASE_SERVICE_ROLE_KEY`** so the column and confidentiality
   probes stop returning `not confirmable`.
6. **Then** run the controlled authenticated payment journey (one real test
   transaction) to prove sign-in → checkout → settlement → entitlement → return.

The expected live result after step 3 is `ok: 547 / missing: 0 / drift: 0` — the
18 missing plus the 1 drifted object resolved by the apply set.

### The remediation is prepared and validated, not merely planned

Checked today so the remaining work is understood precisely:

| Check | Result |
| --- | --- |
| `python3 scripts/validate_convergence_plan.py` | **rc=0** — approval matches the plan |
| Reviewed apply set size | **32 migrations** |
| Apply-set files present in the tree | **32 / 32** (none absent) |
| Missing objects covered by the apply set | **18 / 18** |
| Column-drift items covered | **6 / 6** (targeted `ALTER TABLE ADD COLUMN`) |
| Signature drift covered | **1 / 1** (`save_meeting_decision`) |

So CL-12 is not an open design question. The reviewed set exists, validates, and
every file it names is committed. What remains is the authorized apply against
production — which requires `SUPABASE_DB_URL` and a verified restorable backup.

---

## 5. Decision

**Advertising: NO-GO.** One P1 blocker (CL-12) plus the dependent P1
(authenticated E2E proof) remain. The gate is not waived.

Note the improvement honestly: the production *public* surface is no longer
blocked and now passes 43 live checks. The blocker has narrowed from "the site
is unreachable and the database is unknown" to a single, precisely enumerated
database convergence step with a reviewed procedure already prepared.
