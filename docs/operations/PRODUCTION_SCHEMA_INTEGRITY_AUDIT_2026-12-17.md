# Production schema integrity audit — 2026-12-17

**Mode: read-only.** No migration applied, no write performed, no repair attempted.

## Method

`scripts/verify_production_columns.py` requires PostgREST plus a publishable key
that is embedded in a bundle Cloudflare currently blocks (403), so the audit was
run **directly against the database** instead, which is a stronger source:

1. Enumerate every column of every non-system table.
2. Read all 661 `public` function bodies and all 282 non-internal trigger bindings.
3. Check `NEW.<col>` / `OLD.<col>` against the exact table the trigger is bound to
   (`pg_trigger.tgfoid` → `pg_class`), not against a table name mentioned in the body.
4. Check explicit `INSERT INTO t (col, …)` column lists and `UPDATE t SET col = …`
   assignments against the real columns.
5. Re-verify every reported column with a direct `information_schema` query.

A first pass attributed columns by matching table names inside function bodies and
produced 190 findings, almost all false. That heuristic is discarded; the numbers
below come from exact trigger bindings only.

## Confirmed defects

"Confirmed" = the column was re-queried from `information_schema` and is absent.
"Executed" = the failure was reproduced by running the path.

| # | Object | Missing column(s) | Effect | Severity | Status |
|---|---|---|---|---|---|
| 1 | `accept_invite` → `invites` | `used_at` | every invited user fails to join | **P0** | **executed**; fix in #962 |
| 2 | `queue_email` → `email_events` | `user_id` | welcome/invite emails never queue | **P0** | **executed**; fix in #957 |
| 3 | `create_notification`, `send_notification`, `generate_meeting_report` → `notifications` | `data`, `action_url`, `body` | notification creation raises; the bell has nothing to show | **P0** | confirmed |
| 4 | `check_in`, `check_out` → `attendance_records` | `check_in_date`, `check_in_time`, `check_out_time` | attendance check-in/out raises | **P0** | confirmed |
| 5 | `log_audit_event` → `audit_logs` | `staff_id`, `resource_type`, `details` | audit trail cannot record | **P1** | confirmed |
| 6 | `create_capture`, `finalize_recording`, `increment_capture_view` → `meeting_captures` | `description`, `processing_status`, `view_count` | meeting capture lifecycle raises | **P1** | confirmed |
| 7 | `provision_sso_user` → `staff` | `sso_connection_id` | SSO provisioning raises | **P1** | confirmed |
| 8 | `book_appointment_by_slug` → `clients` | `business_name` | public booking raises | **P1** | confirmed |
| 9 | `update_updated_at_column` trigger on `functional_roles`, `notification_preferences`, `notification_templates`, `decision_log` | `updated_at` | **every UPDATE on these tables raises** — the same defect class as `business_events` (Session 33) | **P1** | confirmed |
| 10 | `create_lead_request`, `transition_demand` → `demand_activity` | `lead_id`, `actor_staff_id`, `action`, `entity_type`, `entity_id`, `details` | demand capture trail raises | **P1** | confirmed |
| 11 | `unlock_achievement` → `user_achievements`; `award_xp*` → `user_xp`, `xp_transactions` | `achievement_id`; `xp_total`, `streak_days`, … | gamification raises | **P2** | confirmed |
| 12 | `track_event`, `track_analytics_event` → `analytics_events` | `staff_id`, `event_category`, `event_properties`, `page_url`, `page_name` | analytics raises | **P2** | confirmed |
| 13 | `save_business_branding` → `business_branding` | `accent_color`, `font_family` | branding save raises | **P2** | confirmed |
| 14 | `link_meeting_to_crm` → `meetings` | `related_entity_type` | CRM link raises | **P2** | confirmed |

## What is NOT claimed

- **Runtime failure is proven for #1 and #2 only.** The rest are confirmed schema
  mismatches; that the function is *reached* by a live UI path is not yet executed
  for each one. Several may be dead code.
- No view was found referencing a missing column — a view cannot compile with one.
- The 5 multi-table trigger findings outside the table above are `TG_TABLE_NAME`
  branching cases and need per-branch review before any conclusion.

## Why this happened

`CREATE TABLE IF NOT EXISTS` is a silent no-op when a table already exists with a
different shape. Production's migration history is largely untracked (29 of 470
repo files recorded by name; 432 legacy rows), so tables were created by a lineage
the repository does not describe, and later migrations that would have added these
columns never took effect. The gates all reported healthy because the tables exist.

## Recommended next actions

1. **Do not repair in bulk.** Each row needs its live call path identified first,
   or the fix will be applied to dead code while the live breakage stays.
2. Start with the P0 rows (#3 notifications, #4 attendance) because both are
   reachable from the core UI on every session.
3. Re-run this audit after each repair; it is a pure read and costs nothing.
4. Treat the audit as a permanent gate: it detects the class that
   `verify_production_contract.py` cannot — a table that exists but lacks the
   columns its own functions write.

## Reproduce

```
python3 scripts/verify_production_columns.py    # needs SUPABASE_URL + SUPABASE_KEY
```
The direct-database variant used here is in this document's Method section; it
requires only `SUPABASE_DB_URL` and performs no writes.

---

## Runtime verification of rows 3 and 4 (2026-12-17)

Executed against production in a single transaction, rolled back; `notifications`
residue re-read as 0 afterwards. Fixtures: one real staff identity, claims set to
that identity, arguments generated from each function's actual signature.

### Row 3 — notification creation: **CONFIRMED RUNTIME FAILURE**

| Call | Result |
| --- | --- |
| `send_notification(p_user_id, p_type, p_title, p_body, p_data, p_priority)` | **SQLSTATE 42703: column "body" of relation "notifications" does not exist** |
| `create_notification` (12-arg) | P0001 `recipient must belong to current business` — an authorization guard firing before the insert, so the column defect was not reached by this call |
| `create_notification` (5-arg) | P0001 `cannot create notification for another user` — same guard, probe artifact |

**Reachability: not established.** No `src/` file calls either RPC. Inserts to
`notifications` are expected to come from database triggers. Whether those
triggers reach the same missing columns, and whether the bell's `SELECT` fails on
the absent `data` / `action_url`, is **unverified**.

### Row 4 — attendance: **SPLIT. The live path works; the legacy path is broken.**

| Call | Result |
| --- | --- |
| `check_in(p_latitude, p_longitude, p_location_name)` | **42703: column "check_in_date" does not exist** |
| `check_out(...)` | **42703: same** |
| `clock_in_staff(p_lat, p_lng, p_accuracy_meters, p_device, p_network_state, p_client_event_id)` | **OK** |
| `clock_out_staff(...)` | **OK** |

The frontend calls `clock_in_staff` / `clock_out_staff`
(`AttendanceQuickAction.tsx:212`, `Attendance.tsx:23,26`). **Attendance is not
broken for customers.** `check_in` / `check_out` are a legacy pair that no
client calls.

**Severity corrected: P0 → retire.** Repairing them would add columns to satisfy
dead code. They should be dropped, or left untouched and recorded as unreachable.
This is precisely the distinction that prevents a repair programme from
"fixing" code that no user can reach.

### What this changes

| Row | Previous | Revised |
| --- | --- | --- |
| 3 notifications | P0 candidate | **P0 confirmed at RPC level; reachability open** |
| 4 attendance | P0 candidate | **not a customer failure — legacy dead code, retire** |

Rows 5–14 remain confirmed schema mismatches with reachability unproven.
