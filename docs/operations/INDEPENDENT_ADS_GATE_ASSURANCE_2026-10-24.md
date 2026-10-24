# Independent release assurance — production convergence and CI runner status

Date: 2026-10-24
Candidate inspected: `reconcile/pre-ads-final-fail-closed` @ `7f74860a`
PR under review: #619 @ `671873d44f01434eb39ad65d91f426189d8de304`
Role: independent verification. No writes, no migrations, no config changes.

## 1. CI runner allocation — still absent, cause reconfirmed upstream

The queueing behaviour changed (runs now sit `queued` rather than failing in
~3s), so I re-ran the purpose-built diagnostic rather than assume.

`runner-probe.yml` — a workflow with **zero `uses:` references** and
`permissions: {}` — dispatched against the current branch:

| Field | Value |
|---|---|
| run | `40120244849` |
| `runner_id` | **0** |
| `runner_name` | `""` |
| `steps` | **0** |
| duration | 4.0s |
| conclusion | `failure` |

Scan of the last 40 runs: **131 jobs, 0 with `runner_id > 0`**.

A workflow whose content is empty still fails before allocation, so the cause is
upstream of workflow content — the account-level Actions condition in
`docs/operations/CI_RUNNER_OUTAGE.md`. The queueing change is a platform-side
symptom, not recovery. **No CI result is obtainable**, and none is claimed.

## 2. Live database state (read-only)

| Measure | Value |
|---|---|
| tables | 537 |
| views | 8 |
| functions | 655 |
| policies | 1295 |
| triggers (non-internal) | 265 |
| migrations recorded | 480 |
| latest recorded version | `20261014134115` |

This materially supersedes the historical "129 ok / 305 missing" baseline — the
live DB has advanced well past it.

## 3. Contract vs live — the gap is real but mis-sized by a name diff

Comparing `production_contract.json` (543 tables / 6 views / 658 functions /
10 buckets) against live:

| kind | contract | live | absent | extra |
|---|---|---|---|---|
| table | 543 | 537 | 43 | 37 |
| view | 6 | 8 | 1 | 3 |
| function | 658 | 641 | 88 | 71 |
| bucket | 10 | 12 | 1 | 3 |

**133 absent in total.** A bare name diff overstates the risk: live evolved a
parallel naming lineage, so several "absent" names have working live
equivalents. Confirmed by inspection, not assumed:

- `can_access_channel` (repo) vs `is_channel_member` (live) — live's helper is
  `prosecdef=true`, so it does **not** create the policy recursion the repo
  closure exists to break.
- `rate_limits` (repo) vs `auth_rate_limits` (live) — same capability, different
  name **and different columns** (`identifier`/`action`, not `key`/`attempts`).
- `security_audit_log` (repo) vs `avenize_audit_events` / `financial_audit_events`
  (live).

I therefore did **not** report the raw 133 as 133 defects.

## 4. The subset that actually matters: absent live AND frontend-referenced

This is the part that breaks a paying customer, and it is small enough to
enumerate. **14 objects**, every one verified absent from the live catalog and
verified referenced in `src/`:

| kind | object | frontend caller |
|---|---|---|
| bucket | `files` | attachment upload |
| table | `comment_attachments` | `CommentsAndTimeline.tsx` |
| function | `my_security_events` | `lib/securityEvents.ts` |
| function | `staff_visible_birthdays` | staff directory |
| function | `staff_hr_sensitive` | staff directory |
| function | `can_export_business_data` | `DataExport.tsx` |
| function | `can_export_scoped_data` | export authorization |
| function | `get_public_booking_context` | `PublicAppointments.tsx` |
| function | `get_public_booking_availability` | public booking |
| function | `post_goods_receipt` | `PurchaseOrders.tsx` |
| function | `save_draft_purchase_order` | purchase orders |
| function | `deactivate_org_unit` | org unit lifecycle |
| function | `record_announcement_view` | announcements |
| function | `record_business_capture` | capture emitter |

**All 14 are defined by migrations in `convergence_plan.approved.json`.**

The remaining **119** absent objects are backend/cron/trigger surface with no
frontend caller: **107 are not in the approved set**, **12 are**. The 107 are the
open convergence question for the primary developer — they are not
customer-visible today, but they are not closed either.

## 5. Live behavioural security probe (read-only, rollback-only)

Every statement ran as `authenticated` with a synthetic JWT inside a transaction
that was **rolled back**. Verified afterwards that no probe row persisted.

**Result: PASS=12, ABSENT=3, LEAK=0.**

Tenant isolation holds live on `staff`, `businesses`, `channels`,
`channel_members`, `messages`, `audit_logs`, `payment_transactions`,
`business_subscriptions`, `email_events`, `kpi_metrics` — an outsider reads
zero rows or is denied on every one.

`is_channel_member` is callable and resolves without policy recursion.

Three privileged helpers are **absent, not exposed**: `check_api_key_usage`,
`cleanup_expired_rate_limits`, `confidentiality_posture`. Absent is a
convergence gap; present-and-callable would be an exposure. They are not the
latter.

### Method note — two bugs in my own probe, both corrected

1. v1 reported a missing function as a failed authorization test. "Does not
   exist" and "reached by an unauthorized caller" are different findings and
   must not be conflated.
2. v2 read `column "key" does not exist` as "object absent". `auth_rate_limits`
   **does** exist with different columns. Existence is now established from the
   catalog, not from error text.

Both were caught by disambiguating the raw error before reporting, which is why
the final probe distinguishes PASS / ABSENT / LEAK.

## 6. A risk to flag before the convergence apply

The approved set contains `zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql`,
which **replaces** live's working `is_channel_member`-based policies with
`can_access_channel`-based ones (drops and recreates policies on `channels`,
`channel_members`, `messages`). Live is currently safe under the older
mechanism. Applying the closure should be verified not to regress that, and
"function exists" is not sufficient evidence — the policies must be confirmed to
resolve without recursion afterwards.

## 7. Status

| Item | State |
|---|---|
| CI | No runner; no CI result obtainable |
| Tenant isolation live | Holds — 10/10 surfaces, 0 leaks |
| Frontend-visible convergence gaps | 14, all covered by the approved set |
| Backend convergence gaps | 107 not in the approved set — open |
| Production writes | None performed |
| Paid ads | **NO-GO** |

Not merge-certified. This document records independent findings only; it changes
no code, migration, workflow, or production configuration.
