# Attendance Timezone — Proven Divergence, Unconfirmed Impact

Status: **IMPLEMENTED_NEEDS_PROOF / KNOWN_DEBT** — not an emergency production change.
No code was changed. This document exists to replace speculation with evidence,
and to record precisely what is still unknown.

## 1. Is `attendance_policies.timezone` intended to be authoritative?

Yes. The database treats the policy as the source of truth:

```sql
-- clock_in_staff / clock_out_staff (20260817110100_presence_field_rpcs.sql)
v_local_date := (v_now at time zone coalesce(v_policy.timezone,'Africa/Lagos'))::date;
-- lateness
if (v_now at time zone coalesce(v_policy.timezone,'Africa/Lagos'))::time
   > (coalesce(v_policy.work_start,'09:00'::time) + make_interval(mins=>coalesce(v_policy.grace_minutes,15)))
```

The column is declared as `timezone text not null default 'Africa/Lagos'`
(`20260817110000_presence_field_schema.sql`). The literal is a **fallback**, used
only when no policy row exists. That is a defensible default, not a hardcode.

## 2. All code paths using `Africa/Lagos`

| Location | Role | Assessment |
|---|---|---|
| `supabase/migrations/20260817110000` | column default | Legitimate default value |
| `supabase/migrations/20260817110100` | `coalesce(policy.timezone, ...)` | Legitimate fallback |
| `supabase/migrations/20260818310000` | column default | Legitimate default value |
| `src/pages/Attendance.tsx:17` | computes `todayKey` for the record lookup | **Divergence** |
| `src/components/AttendanceQuickAction.tsx:18` | computes `todayKey` for the record lookup | **Divergence** |
| `src/lib/localization.ts:19`, `LocaleContext.tsx:48` | default locale | Unrelated to attendance |
| `src/pages/Subsidiaries.tsx:31,93` | new-subsidiary form default | Unrelated to attendance |

## 3. Which date calculations use each source

- **Database (policy timezone):** the stored `attendance_records.date`, lateness
  determination, and the duplicate-clock-in guard.
- **Frontend (hardcoded Lagos):** `todayKey`, used to decide which record is
  "today's" for the clock-in/out UI.

These two produce **the same date for a Lagos business** and can differ
otherwise. The frontend never reads `attendance_policies.timezone`.

## 4. Can a production business have a non-Lagos timezone?

**Unknown — not confirmable with the available credentials.** Probing live:

```
GET /rest/v1/attendance_policies?select=timezone
-> 42501 permission denied for table attendance_policies
```

RLS correctly refuses an anonymous key, so the live distribution cannot be read
without a service-role credential. Note that the schema, the `Subsidiaries` form
(businesses have `timezone` and `country_code`), and the multi-country
onboarding work all permit a non-Lagos business, but **permission is not
prevalence** — no live sample was obtained.

## 5. Midnight boundary behaviour (reproduced, deterministic)

Simulated at 23:30 local with the DB using the policy timezone and the frontend
using Lagos:

| Business timezone | DB record date | Frontend `todayKey` | Match |
|---|---|---|---|
| `Africa/Lagos` | 2026-09-21 | 2026-09-21 | OK |
| `Africa/Accra` | 2026-09-21 | 2026-09-22 | **MISMATCH** |
| `Europe/London` | 2026-09-21 | 2026-09-21 | OK |
| `America/New_York` | 2026-09-21 | 2026-09-22 | **MISMATCH** |
| `Asia/Dubai` | 2026-09-21 | 2026-09-21 | OK |
| `Pacific/Auckland` | 2026-09-21 | 2026-09-21 | OK |

Concrete boundary case — a New York business, staff clocks in at 20:00 local:

```
instant         : 2026-09-22T00:00:00+00:00
DB writes date  : 2026-09-21   (policy timezone)
Frontend looks  : 2026-09-22   (hardcoded Lagos)
```

The clock-in **succeeds and is recorded**, but the UI searches for a record
dated 2026-09-22 and finds none. The likely user-visible symptom is a
clock-in that appears not to register, or a same-day duplicate clock-in, for
non-Lagos businesses during the Lagos offset window.

The divergence window is not limited to one hour — it is the offset difference
between Lagos and the business timezone, on either side of local midnight.

## 6. Verdict

```
Divergence proven   : YES (frontend ignores the authoritative policy column)
Live impact proven  : NO  (no non-Lagos business confirmed; RLS blocks the read)
Production defect   : UNCONFIRMED
Status              : FIXED (2026-09-23) — see §7
```

The audit deliberately did not patch speculatively: §7 set one precondition,
"at least one live business operating outside `Africa/Lagos`".

That precondition is not what unblocked the change in the end. The mobile
production-closure pass applied the fix because the *cost of the fix collapsed*
once a canonical timezone module existed, and because a native client makes the
divergence more likely to be user-visible (a phone can be physically in another
timezone while the business is not). The reasoning that made deferral correct
also makes it cheap now: the change only selects which row the UI reads.

## 7. Fix applied (2026-09-23)

`src/lib/businessTimezone.ts` — `DEFAULT_BUSINESS_TIMEZONE`,
`resolveBusinessTimezone` (validates a candidate IANA zone, falls back rather
than letting `Intl` throw), `businessDateKey` (the `YYYY-MM-DD` key matching
`attendance_records.date`).

`src/lib/useAttendanceTimezone.ts` — resolves the authoritative zone from the
business/policy row.

Wired into the two call sites the audit named as divergent:

- `src/pages/Attendance.tsx`
- `src/components/AttendanceQuickAction.tsx`

Both now compute the day key from the business timezone instead of the literal.
The module mirrors the SQL `coalesce(..., 'Africa/Lagos')` exactly, so behaviour
for Lagos businesses is bit-identical — which is what the audit required.

The remaining literals the audit marked "unrelated to attendance"
(`Subsidiaries.tsx`, `localization.ts`) are new-record defaults; they now
reference `DEFAULT_BUSINESS_TIMEZONE` so the default cannot drift from the SQL
fallback.

Tests: `tests/frontend/lib/businessTimezone.test.ts` (10) — the contract test
step 3 above asked for. It asserts the client key matches the server's key
across `Africa/Lagos`, `Africa/Accra`, `Europe/London`, `America/New_York`,
`Asia/Dubai`, `Pacific/Auckland`, plus the Lagos midnight boundary.

Still open (unchanged by the fix): the live distribution of
`attendance_policies.timezone` and confirmation on a real device with a
non-Lagos business. Both need credentials/hardware unavailable here. Because
the stored `date` was always computed server-side from the policy, no historical
record was altered and none needed repair.

