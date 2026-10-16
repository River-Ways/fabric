# Avenize — Owner Action Sheet (2026-10-16)

Two external prerequisites gate the release. Neither can be supplied by code.
This sheet names, for each: the owner, the evidence required, the exact command
or approved workflow to run **after** the prerequisite is satisfied, and the
stop conditions. Nothing here authorizes a manual SQL change.

The release position is unchanged: **advertising NO-GO**, code frozen, 0
production writes. This sheet exists to make the blockers easier to resolve, not
to bypass them.

---

## Track A — Production database recovery (CL-12)

**Owner:** the authorized owner/operator of the Supabase project
(`kgsgqvatyleetyquffya`).

### A1. Provide access through the approved path

- Establish `SUPABASE_DB_URL` in the operator's secret-management environment —
  **not** pasted into chat, a PR, or a log. The apply script never echoes it and
  sanitizes captured output.
- **Completion condition:** the operator can run the preflight below and reach
  the connection, without the value appearing anywhere.

### A2. Establish and verify a recoverable backup

- Take a backup and **restore it** to prove it is restorable. `BACKUP_CONFIRMED=yes`
  is an acknowledgement, not proof.
- **Completion condition:** a restore of the pre-change backup has been performed
  and its outcome recorded (time, size, restore target, result).
- **Stop condition:** no verified restorable backup → do not proceed.

### A3. Run the approved, reviewed procedure

```sh
# 1. Reconcile drift and regenerate the plan from LIVE reports (read-only)
python3 scripts/plan_migration_convergence.py          # refuses placeholder input

# 2. Confirm the reviewed set is the approved one
python3 scripts/approve_convergence_plan.py --check     # "approval matches the current plan"

# 3. Validate without applying
bash scripts/apply_convergence_plan.sh --dry-run        # lists 13, touches nothing

# 4. Apply, with backup acknowledged
SUPABASE_DB_URL=... BACKUP_CONFIRMED=yes bash scripts/apply_convergence_plan.sh

# 5. Verify
bash scripts/verify_live_db.sh
APP_URL=https://app.avenize.com bash scripts/verify-production.sh
```

**Completion condition:** `verify-production.sh` prints `PRODUCTION READY`
(0 failing checks).

### A4. Stop conditions (do not continue past any of these)

- `approve_convergence_plan.py --check` does **not** say the approval matches.
- Any plan item is `NEEDS_REVIEW` **and** its reason is destructive DDL.
- The apply script exits non-zero (see the failure playbook below).
- Post-apply verification does not report ready.

---

## Track B — GitHub Actions quota (CL-13)

**Owner:** the repository/account owner.

### B1. Restore the account's Actions allowance

Inspect **Settings → Billing and plans → Actions** for a spending limit or
exhausted quota, and the account-level Actions enablement. This environment
cannot read it: `/actions/permissions` and `/users/…/settings/billing/actions`
both return **403 Resource not accessible by integration**.

**Evidence of the condition (measured, not inferred):** every job fails with
`runner=` empty and `steps=0` — failure **before** runner allocation. That is a
quota/allocation state, never a test signal.

### B2. Re-prove allocation

```sh
gh workflow run runner-probe.yml --repo akinsify00511-cpu/fabric
```

**Completion condition:** the probe job reports allocated (no longer
`runner=` empty / `steps=0`). Only then is CI evidence meaningful again.

### B3. Then the authorized deployment

```sh
gh workflow run cloudflare-production.yml --repo akinsify00511-cpu/fabric \
  -f confirm=PROMOTE -f ref=main
```

**Critical:** this promotion workflow uses `runs-on: ubuntu-24.04`, a standard
**hosted** runner. The same exhaustion that blocks CI therefore **also blocks
the promotion path**. Restoring CI and restoring deployment are **one blocker,
not two** — do not schedule them as separate dependencies.

**No alternative path is authorized.** Self-hosted is unregistered; Cloudflare
Workers Builds (automatic Git deploys) is disabled by release policy; Vercel is
not the production path. Any future alternative needs explicit policy approval,
access controls, auditable artifacts, and deployment verification.

---

## Failure playbook — if the apply halts mid-set (CL-12, Angle 3)

The apply script applies the 13 migrations **in order** with `ON_ERROR_STOP=1`
and **halts on the first failure**. It does **not** reverse migrations already
committed — each migration is its own transaction, so a failure at #6 leaves
#1–#5 applied.

**What to do**

1. Read `supabase/convergence_apply_ledger.txt`. It records, per file: the git
   HEAD, each migration's sha256, an `APPLIED`/`FAILED` line, and a
   `HALTED on first failure after N/13` line.
2. Run `scripts/probe_convergence_state.py` to observe the actual live state
   rather than assuming it. **Partial application is detected from the ledger
   plus that probe, never from exit codes alone.**
3. Do not continue blindly. Either patch the failing migration (then a fresh
   `plan_migration_convergence.py` → `approve_convergence_plan.py` cycle, which
   re-pins hashes) or record the item BLOCKED with cause.
4. If you choose to recover from the pre-change backup instead, that path is
   already verified by A2.

**Ordering fact worth knowing before you start:** all **16** drifted columns are
repaired by a **single** migration in the set —
`20261016120000_convergence_residual_column_repair.sql` (**#6 of 13**). A failure
at #1–#5 means the column repair never runs, and the column drift persists even
though some migrations applied. The residual migration is guarded by
`to_regclass(...)`, so it is safe if a table is absent but is a no-op for a table
that does not exist — check the probe, not the ledger alone.

**Idempotency:** the set's items are `SAFE` (additive/idempotent) or
`TARGETED_REPAIR_REQUIRED` (additive column repairs, also idempotent). Three
items are `NEEDS_REVIEW` for a *reason only*: their defining migration declares a
table with `CREATE TABLE IF NOT EXISTS`, which is a no-op on an existing table.
That is precisely why the targeted column-repair migration exists — replaying the
defining migration cannot add the missing columns.

---

## What each remaining discrepancy actually protects (Angle 4)

Every measurement below is from the saved Step 1 baseline; each maps to a
customer-facing consequence and the exact check that proves the repair.

| Discrepancy | Capability / control | Failure mode if unresolved | Proof after repair |
|---|---|---|---|
| `missing: can_export_business_data` | **P0** export authorization | Without it the export boundary stays closed; the defect it closes is that `export-business-data` ran with the service role (bypassing RLS) and never checked the caller's *role*, so any `staff` member who could invoke it received a full dump of every exportable table — incl. `staff`, `payroll_records`, `staff_contracts`, financials | RPC answers for an authorized member and **denies** a non-member |
| `missing: my_security_events` | Own-account security activity | The `audit_logs` source is owner/admin-only, so an ordinary employee cannot answer "was my account accessed?" — they get zero rows | RPC returns the **caller's** events only |
| `missing: staff_hr_sensitive` | **COL-03** field-level privacy | `staff_member_read` is row-level only and `authenticated` holds SELECT on every `staff` column, so any member could read a colleague's `date_of_birth` / `emergency_contact` | Non-privileged caller cannot read the sensitive fields |
| `missing: demand_funnel` | Demand-capture funnel reporting (CRM→revenue) | Lead→quote→order funnel reporting is empty | Funnel returns real counts for a seeded chain |
| `missing: reconcile_email_campaign` | Email campaign reconciliation | Campaign state cannot be reconciled | RPC reconciles a campaign event |
| `missing: record_announcement_view` | Announcement read tracking | Announcement views are not recorded | View increments once per user |
| `missing: record_business_capture` | Business capture emitter (§ event bus) | Captures do not emit to the event bus | A capture produces exactly one event |
| `missing: comment_attachments` (table) | Document/record attachments | Attachment uploads fail (PGRST205) | Table present; insert then read succeeds |
| `drift: save_meeting_decision` | Meeting decision recording | Ambiguous overload → call fails ("could not choose a best candidate") | Resolves to a **single 4-arg** candidate |
| 16 columns (`demand_activity.*`, `business_branding.*`, `cost_centers.*`, `activity_timeline.entity_type`, `comments.entity_type`, `meeting_captures.deleted_at`) | Branding, cost centres, activity/comments, demand activity, meeting-capture soft delete | Selects naming the absent column fail the *whole* query → the page shows an empty state, not an error (silent) | Each column reads back after repair; the affected page populates |
| `missing edge: maxkb-knowledge` | Optional AI knowledge adapter (CL-14) | Optional feature unavailable | Deliberately **not** on the critical path |

**Security-closure sequencing (read before applying):** three of the missing
objects are P0/COL-03 *security* closures. Until they are applied, the control
they close is **not** active. Do not read "0 schema discrepancies" as "security
is proven" — the closures must be applied **and** their deny-paths demonstrated.

**Why this matters:** zero schema discrepancies is necessary, not sufficient.
The release decision requires the *journeys* below to be demonstrated, not merely
the contract to be green.

---

## Customer-journey proof protocol (Angle 5)

Prepared **now** so the team moves straight into verification the moment CL-12
clears. Use controlled test accounts and approved test-payment arrangements.
A successful checkout **redirect** is not proof of payment or entitlement.

| # | Journey | Evidence required | Fail signal |
|---|---|---|---|
| 1 | Sign-up / sign-in / role-appropriate onboarding | Each supported user type lands on the correct destination | Wrong home, or onboarding loop |
| 2 | Create data → persists after a **fresh session** | Re-login shows the created record | Data absent after reload |
| 3 | Tenant isolation | Attempt to read another organisation's rows | Any cross-tenant row returned |
| 4 | Checkout | Correct plan and amount presented; server-generated checkout | Browser-supplied price honoured |
| 5 | Server-side payment verification | Provider independently confirms the reference | Entitlement granted on redirect alone |
| 6 | Entitlement activation | Subscription state changes **only** after verification | Entitled without a verified payment |
| 7 | Failure / retry / duplicate notifications / idempotency | Repeated callbacks do not double-apply | Duplicate entitlement or ledger row |
| 8 | Sign-out and return | Session ends; returning user is not re-onboarded | Stale session or forced re-onboarding |

---

## Release-decision claim ladder (Angle 6)

Each rung needs its own evidence. A lower rung must never be reported as a
higher one.

| Claim | Evidence | Current |
|---|---|---|
| Code merged | commit on `main` | ✅ `a980cf0b` |
| Local tests passed | `verify-local-ci.sh --all` | ✅ 58 PASS / 0 FAIL / 0 BLOCKED |
| Production changes applied | apply ledger + live probe | ❌ 0 migrations applied |
| Production contracts verified | `verify-production.sh` = READY | ❌ 8 missing / 1 drift / 16 columns |
| Customer journeys demonstrated | protocol above, in production | ❌ not yet attempted |
| Release authorized | all rungs above | ❌ advertising **NO-GO** |

---

## Deliberately not doing while blocked

- Adding more planner safeguards without a concrete uncovered failure mode.
- Deploying MaxKB (CL-14) while the core release is blocked.
- Reopening the superseded UI/UX branch.
- Switching to Vercel or improvising a deployment path around the quota.
- Applying SQL manually because the approved process is waiting for credentials.
- Starting advertising on the strength of local tests or sitemap health.
