# Production migration evidence — 2026-12-03

Read-only measurement of the production database against the committed contract.
No DDL, no writes, no applies. Every statement ran inside a `read_only`
transaction with a 30–60 s `statement_timeout`.

Target: the Supabase project the repository treats as production
(`kgsgqvatyleetyquffya`, EU North pooler). PostgreSQL 17.6.

---

## Headline

| Measure | Value |
| --- | --- |
| Contract objects | 1205 (544 tables, 6 views, 645 functions, 10 buckets) |
| Present in production | **1086** |
| Absent | **119** (43 tables, 1 view, 74 functions, 1 bucket) |

Production does **not** currently satisfy the committed contract. This is the
concrete input the Ads Gate needs for its "production migration head / edge
functions" row, which was previously marked *Unproven*.

## The migration tracker is not a reliable record — this matters

The obvious approach is to compare `supabase_migrations.schema_migrations`
against the local chain. That produces a **wrong** answer here:

- The tracker holds 494 versions, all 14-digit CLI timestamps.
- It contains **zero** three-digit versions, so the early `001`–`110`-style
  files were applied by another path and never recorded.
- It is **sparse even within 14-digit range**: `20261008103000` and
  `20261008200000` are both absent from the tracker, yet they are older than the
  tracker's maximum (`20261107090945`).

So "tracker head" does not bound what has been applied. Comparing against it
yields ~360 "unapplied" files, which is a **recording gap, not an application
gap** — production clearly has 538 tables and 659 functions. Equally, taking the
head at face value would have produced the opposite error: "only 2 migrations
behind".

**Only object-level probes are trustworthy here.** That is what this report uses,
and it is why the numbers above are stated as presence/absence rather than as a
migration count.

## What is absent

Full list: `/tmp/prod_missing.json` (regenerate with the probe in
`scripts/` — see *Reproducing* below). Grouped by significance:

**Newest work (genuinely unapplied migrations)**

- `sarah_daily_usage`, `consume_sarah_daily_quota` — from `20261117210000`,
  the migration whose missing regeneration caused the stale-artifact defect
  fixed in PR #863. Production is missing the objects, not just the manifest.

**Older work recorded as applied but absent**

- `comment_attachments` (from `20261008103000`), and the `files` bucket that the
  same migration creates. Comment attachments therefore cannot work.
- `unified_maintenance` (view).

**Tenant / authorization functions — these are protections that are not live**

- `can_access_channel`, `can_manage_handoff`, `can_react_to_message`,
  `guard_handoff_status_transition`
- `enforce_tenant_insert_ownership`, `enforce_operational_insert_boundary`,
  `enforce_notification_recipient_tenant`
- `user_in_business`, `is_business_member`, `has_business_role`
- `export_authority_for_user`, `can_export_business_data`, `can_export_scoped_data`
- `staff_hr_sensitive`, `staff_visible_birthdays`

**Other notable absences**

- `validate_invite_token` — invite acceptance path
- `record_business_capture` — capture flow
- `usage_module_adoption`, `usage_cross_business_adoption` — owner/builder analytics
- `run_platform_health_check`, `riverways_account_deletion_queue`

## Absences are internally consistent, not half-applied

Before concluding "broken", each significant absence was checked for a live
consequence. They are missing **together with the policies that reference them**,
which is the benign shape: the feature is simply not deployed, rather than
deployed against a missing function.

Example — the chat/collaboration hardening (2026-10-14):

| Check | Production |
| --- | --- |
| `can_access_channel` exists | **No** (absent in all schemas) |
| `channels` policies referencing it | **0** of 6 |
| `channel_members` policies referencing it | **0** of 5 |
| `messages` policies referencing it | **0** of 7 |

Production still runs the pre-hardening policies (`Channels visible to members`
via a `staff` subquery; `channel_members` via `is_channel_member`;
`messages` via a `channel_members` subquery). So no query errors from the
missing function — but the over-permissive and recursion-prone policy shape that
the October work replaced is what is actually live.

## One concrete user-facing defect

`beta_feedback` has **RLS enabled and only a SELECT policy — no INSERT policy**:

```
beta_feedback: 1 policy
  "Beta feedback admin only" [SELECT]
RLS enabled: true
```

`authenticated` does not bypass RLS (`rolbypassrls = false`), and
`src/components/BetaFeedbackButton.tsx:51` inserts **directly** into the table
with no RPC alternative. Every feedback submission is therefore denied.

The committed-but-unapplied `20261119220000_harden_beta_feedback_analytics_tenant_scope.sql`
creates exactly the missing policy
(`beta_feedback_insert_own_staff_business`). The fix is written; it is not
applied.

`analytics_events` is in better shape — its live INSERT policies are already
tenant-scoped (`business_id IN (SELECT business_id FROM get_current_staff())`)
or user-scoped (`auth.uid() = user_id`), so the unapplied hardening there is
defence-in-depth (binding `staff_id` to the caller, and narrowing SELECT away
from `manager`), not a live cross-tenant hole.

## Method and limits

- Presence is checked **by name** against `pg_catalog` (`pg_class` for
  tables/views, `pg_proc` for functions, `storage.buckets` for buckets). A
  function present under any signature counts as present, so this is a
  **lenient** check: it under-reports absence, never over-reports it.
- A sample of absent names (`is_business_member`, `user_in_business`,
  `has_business_role`, `can_access_channel`, `validate_invite_token`,
  `record_business_capture`, `usage_module_adoption`) was re-checked across
  **all** schemas, not just `public`; all were genuinely absent.
- Production has 659 public functions against the contract's 645, so production
  also carries objects the contract does not describe. This probe measures
  contract coverage only; it does not characterise the extra objects.
- No end-to-end behaviour was tested. Presence/absence is a structural fact, not
  a claim that every present feature works.

## Reproducing

```
pip install "psycopg[binary]"
SUPABASE_DB_URL=... python3 scripts/probe_production_contract_objects.py
```

The probe is read-only and prints present/absent counts plus the absent list.

## What this does not authorise

Applying migrations to production is **not** done here and is not implied by
this report. The 119 absences are the evidence a controlled apply needs; the
apply itself requires explicit authorisation and the reviewed convergence plan.
