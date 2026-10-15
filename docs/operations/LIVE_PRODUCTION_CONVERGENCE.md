# Live production convergence — exact remaining work

**Status: EXTERNAL — one command, needs `SUPABASE_DB_URL`.**

Everything the ads gate is still waiting on reduces to this: the live Supabase
database has not received the committed migration chain. Nothing else in the
repository is holding the release.

## The two failing live checks

`APP_URL=https://app.avenize.com bash scripts/verify-production.sh` →
**43 passed / 2 failed / 0 not confirmable.**

| Check | Result | Cause |
|---|---|---|
| Database/RPC | FAIL | 8 objects absent + 8 signature/overload-drifted live |
| Database columns | FAIL | 16 columns absent live |

Both are **DEPLOYMENT_DRIFT**: every object is defined by a committed migration
and every one is present on a fresh `postgres:15` after the full chain applies
(verified 464/464). The chain is correct; production simply has not run it.

### Correction: the drift count was under-reported (2026-10-14)

The earlier "2 signature-drifted" figure came from a generator defect, not from
a cleaner production state. The generator compared a `DROP FUNCTION`'s argument
list — types only, e.g. `get_invite_info(TEXT)` — against a recorded CREATE
signature (`name type`). The comparison never matched, so every overload a DROP
retired stayed in the manifest, and the verifier then reported a function as
present on the first stale overload that resolved. Fixing both (type-only
matching, document-order DDL, and a partial-overload verdict in both probes)
raises the honest count to **8 drifted**:

| Function | Live state | Canonical |
|---|---|---|
| `save_meeting_decision` | only 3-arg | 4-arg (`+ p_status`) |
| `accept_invite` | only `(p_token, p_staff_name)` | also 5-arg |
| `bootstrap_business` | only 3-arg | also 4-arg |
| `create_human_decision` | only 6-arg | also 7-arg (`+ p_step_up`) |
| `decide_human_decision` | only 3-arg | also 4-arg (`+ p_step_up`) |
| `get_org_chart` | only 1-arg | also no-arg |
| `meeting_analytics` | only 1-arg | also no-arg + `p_business_id` |
| `record_analytics_event` | 2 of 3 | `event_type` variant absent |
| `transition_demand` | only 3-arg | also 4-arg (the one the frontend calls) |
| `update_user_engagement` | only 4-arg | also 5-arg (`+ p_feature_name`) |

`transition_demand` is a **live user-facing break**, not a cosmetic one:
`src/lib/demand.ts` calls the 4-arg form and the live database answers
`PGRST202 Could not find the function public.transition_demand(p_entity,
p_entity_id, p_to_status, p_lost_reason)`. The old gate could not see this
because it returned "present" as soon as the 3-arg overload resolved.

## The 8 missing objects

| Object | Defined in |
|---|---|
| `comment_attachments` (table) | `20261008200000_shadowed_schema_column_repair.sql` |
| `can_export_business_data` | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| `demand_funnel` | `zzzaaa_demand_capture.sql` |
| `my_security_events` | `zzzc_my_security_events.sql` |
| `reconcile_email_campaign` | `20261010100000_email_events_processing_claim.sql` |
| `record_announcement_view` | `20260914190000_harden_mass_assignment_column_privileges.sql` |
| `record_business_capture` | `zzzzzz_capture_emitter.sql` |
| `staff_hr_sensitive` | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |

Three of these are **authorization closures** (`can_export_business_data`,
`staff_hr_sensitive`, `my_security_events`). Their absence is not an open hole:
the functions they guard are themselves absent, so the guarded capability is
unreachable rather than unguarded. Applying the chain adds the closure *with*
the capability, in the same transaction.

### Signature drift (2 objects)

These exist live under a **different signature** than the contract records.
That is worse than absent: `CREATE OR REPLACE FUNCTION` cannot replace across
identity arguments, so replaying the chain ADDS an overload, and when the stale
overload's parameter names are a subset of the canonical signature a
named-argument call matches both and PostgreSQL refuses it — *"Could not choose
a best candidate function."*

| Function | Live signature | Canonical signature |
|---|---|---|
| `save_meeting_decision` | `(p_meeting_id, p_decision_text, p_rationale)` | `(p_meeting_id, p_decision_text, p_rationale, p_status)` |
| `transition_demand` | `(p_entity_id, p_entity_type, p_new_status)` | `(p_entity, p_entity_id, p_to_status, p_lost_reason)` |

`src/lib/businessOS.ts` calls `save_meeting_decision` with exactly the three
names the stale overload accepts, so the call is ambiguous on the live
database. `zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql` drops
the stale overload after the canonical definition lands, making the canonical
signature the only candidate. `transition_demand`'s overloads are both
intentional and are already disambiguated by parameter name at every call site,
so they are preserved.

## The 16 missing columns

`activity_timeline.entity_type`; `business_branding.{address,custom_name,custom_tagline,email,phone,website}`;
`comments.entity_type`; `cost_centers.{code,name}`;
`demand_activity.{action,details,entity_id,entity_type,lead_id}`;
`meeting_captures.deleted_at`.

Root cause is the documented `CREATE TABLE IF NOT EXISTS` shadowing class: an
earlier migration created each table first, so the later file that declares the
canonical columns was a silent no-op. `20261008200000_shadowed_schema_column_repair.sql`
repairs `comments`/`activity_timeline`; the remaining tables need the chain.

**Client impact today.** Every consumer fails closed — no crash, no fabricated
value:

| Column(s) | Consumer | Current behaviour |
|---|---|---|
| `demand_activity.*` | `src/lib/demand.ts` | activity list returns `[]` |
| `comments.entity_type` | `CommentsAndTimeline.tsx` | comments empty / insert rejected |
| `business_branding.*` | branding read | branding falls back to defaults |
| `cost_centers.*` | cost centre read | empty list |
| `meeting_captures.deleted_at` | capture list | soft-delete filter inert |
| `activity_timeline.entity_type` | activity feed | empty |

## Convergence

```bash
export SUPABASE_DB_URL='postgresql://postgres:<password>@db.kgsgqvatyleetyquffya.supabase.co:5432/postgres'
bash scripts/apply_migrations_live.sh          # idempotent, two-pass
bash scripts/verify_live_db.sh                 # per-object re-probe
APP_URL=https://app.avenize.com bash scripts/verify-production.sh
```

Expected after apply: **45 passed / 0 failed**, `RESULT: PRODUCTION READY`.

## Why this cannot be done from the repository

No database credential exists in the build environment. Checked and empty:
`SUPABASE_DB_URL`, `DATABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`,
`SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`. The publishable key that the
verification scripts self-calibrate can only read, and RLS correctly refuses
anonymous writes — which is the same control that makes the app safe.
