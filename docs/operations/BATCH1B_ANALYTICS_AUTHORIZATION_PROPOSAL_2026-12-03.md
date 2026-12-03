# Batch 1b proposal — analytics authorization model

**Status: SUPERSEDED by `BATCH1B_APPROVAL_RECORD_2026-12-03.md`.**

The proposal below was written before the audit. The audit changed the design:
no column is added, and the two client INSERT policies are removed rather than
rewritten. Read the record for the implemented, verified state.

The original Batch 1 bundled an `analytics_events` policy rewrite with the
beta-feedback fix. That bundle could not apply (missing `staff_id`) and, on
inspection, was solving the wrong problem. This proposes the model the data
actually needs.

---

## 1. What exists in production

### Writers

| Writer | Signature | `authenticated` can execute |
| --- | --- | --- |
| `record_analytics_event` | `(uuid,uuid,text,text,jsonb)` | **no** |
| `record_analytics_event` | `(uuid,uuid,text,text,text,text,text,jsonb,integer,text)` | yes |
| `track_analytics_event` | `(text,jsonb,uuid,uuid)` | **no** (service_role only) |

Both `record_analytics_event` overloads are `SECURITY DEFINER` and derive
identity server-side: the 10-arg body rejects any `p_user_id` that is not
`auth.uid()` and derives `business_id` from the caller's `staff` row. Neither
references `staff_id`.

### Policies on `analytics_events` (5)

| Policy | Command | Scope |
| --- | --- | --- |
| `Analytics events admin only` | SELECT | `business_id IS NULL` OR own business + owner/admin |
| `Analytics events append` | INSERT | `business_id IN (SELECT business_id FROM get_current_staff())` |
| `Analytics events view` | SELECT | own business + owner/manager |
| `analytics_events_insert_own` | INSERT | `auth.uid() = user_id` |
| `analytics_events_select_own` | SELECT | `auth.uid() = user_id` |

### Table shape

15 columns; **no `staff_id`**. `authenticated` holds INSERT, UPDATE, DELETE and
SELECT at table level.

## 2. What the frontend actually does

- **No client INSERT.** `grep` across `src/` finds five references to
  `analytics_events` and every one is a `select`. There is no `.insert(` or
  `.upsert(` on the table anywhere.
- **No client call to `track_analytics_event`.** Zero call sites.
- Writes go through `record_analytics_event` at three sites:
  `eventTracker.ts:355` (10 args), `analyticsSafe.ts:29` (10 args),
  `analytics.tsx:76` (**5 args**).

Consequences:

1. The two INSERT policies guard a write path that no longer exists. They are
   dead permissive surface.
2. `track_analytics_event` is an unused second writer. Granting it to
   `authenticated` would add a capability nothing calls — pure risk.
3. `analytics.tsx` calls the **5-arg** overload, which `authenticated` cannot
   execute. That call is wrapped in a swallowing `try/catch`, so those events
   are silently discarded. This is a real, currently-live defect — and it is a
   grant/signature mismatch, not a missing column.

## 3. Proposed model

**One writer, server-derived identity, no client writes to the table.**

1. Keep `record_analytics_event` (10-arg) as the canonical writer. It already
   enforces that the caller can only record events as themselves, and derives
   the business from `staff`.
2. Grant the 5-arg overload to `authenticated` **or** change `analytics.tsx` to
   call the 10-arg signature. Prefer the frontend change: one signature in use
   is simpler than two granted overloads that can drift.
3. Revoke `INSERT`, `UPDATE` and `DELETE` on `analytics_events` from
   `authenticated`; keep `SELECT`.
4. Drop the two INSERT policies (`Analytics events append`,
   `analytics_events_insert_own`) — with client writes gone they only widen
   access.
5. **Do not add `staff_id`.** No writer uses it, no reader uses it, and the
   canonical writer derives identity without it. Adding it would be schema
   change with no consumer.
6. **Do not grant `track_analytics_event`.** Leave it `service_role`-only and
   mark it deprecated in a comment. It is a second, weaker writer
   (client-supplied ids, and a JWT-claim fallback) with no callers.

### Why this is better than the original approach

| Original plan | Proposed |
| --- | --- |
| Add `staff_id`, a column nothing reads or writes | No schema change |
| Add a stricter INSERT policy | Remove the INSERT path entirely |
| Leave 4 permissive policies OR-ing with the new one | Policies that no longer serve a purpose are dropped |
| Grant a new capability to `authenticated` | Adds no capability; fixes one broken call site |

## 4. Sketch (not written, not applied)

```sql
-- 1. client writes to analytics_events end
DROP POLICY IF EXISTS "Analytics events append"      ON public.analytics_events;
DROP POLICY IF EXISTS "analytics_events_insert_own"  ON public.analytics_events;
REVOKE INSERT, UPDATE, DELETE ON public.analytics_events FROM authenticated;

-- 2. the only writer keeps working (SECURITY DEFINER, owner-privileged)
--    no change needed

-- 3. retire the duplicate writer's client-facing surface
COMMENT ON FUNCTION public.track_analytics_event(text,jsonb,uuid,uuid)
  IS 'Deprecated: use record_analytics_event. service_role only; no client callers.';
```

Plus a frontend change in `analytics.tsx` to use the 10-arg signature.

## 5. Verification that would be required

| # | Case | Expected |
| --- | --- | --- |
| 1 | member calls `record_analytics_event` (10-arg) | row written with server-derived business |
| 2 | caller passes another user's `p_user_id` | rejected (`42501`) |
| 3 | `anon` calls it | rejected |
| 4 | `authenticated` inserts directly into the table | denied |
| 5 | owner/admin selects own business's events | allowed |
| 6 | ordinary staff selects another user's events | only their own (`select_own`) |
| 7 | `analytics.tsx` flush path | event actually lands (regression test for the silent drop) |

## 6. Open questions for the owner

1. **Is `analytics_events` retention/PII reviewed?** It stores `page`,
   `user_agent` and `ip_address`. Out of scope here, but the model above does not
   change what is stored.
2. **Should `select_own` remain?** It lets any user read their own events,
   which is the basis for the gamification features. Removing it would break
   those.
3. **Is `track_analytics_event` kept at all?** If nothing calls it, deleting it
   is cleaner than deprecating it — but deletion is irreversible and needs a
   separate decision.

## 7. Sequencing

1b stays outside the execution sequence until these questions are answered. It
is independent of 1a, 2a and 2b.
