# Batch 1b approval record — analytics write authorization

**Status: PREPARED AND VERIFIED. NOT APPLIED TO PRODUCTION.**

Applying `20261203130000_analytics_write_authorization.sql` to production requires
a separate explicit authorization. Batch 1a was applied and verified separately
(see `BATCH1A_APPROVAL_RECORD_2026-12-03.md`).

| | |
| --- | --- |
| **Frontend change** | `src/lib/analytics.tsx` — 5-arg call → canonical 10-arg |
| **Migration** | `supabase/migrations/20261203130000_analytics_write_authorization.sql` |
| **Rollback** | `docs/operations/rollback/20261203130000_analytics_write_authorization_rollback.sql` |
| **Columns added** | none |
| **Tables created** | none |
| **Target** | Production `kgsgqvatyleetyquffya`, PostgreSQL 17.6 |

## 1. The defect

`src/lib/analytics.tsx` called `record_analytics_event` with five arguments. The
five-argument overload is granted to `postgres` and `service_role` only, so every
user-context call failed. Verified on production as a real `authenticated` user
with a real JWT subject:

```
record_analytics_event 5-arg with real jsonb -> permission denied for function record_analytics_event
record_analytics_event 10-arg               -> succeeded
```

The failure was invisible because the call sat inside `try { await ... } catch {}`.
A supabase-js table/RPC call resolves with `{ error }` and does not throw, so the
catch block could never run and the rejection was never observed.

## 2. Additional defect found during the audit

**Cross-tenant write was permitted.** `analytics_events_insert_own` checked only
`(SELECT auth.uid()) = user_id` — not the business. Any authenticated user could
insert a row attributed to themselves but tagged with **any** `business_id`.
Verified on production:

```
direct INSERT, own business     -> ALLOWED
direct INSERT, FOREIGN business -> ALLOWED
```

`Analytics events append` is the second permissive INSERT policy and applies to
`PUBLIC`; the two OR together, so neither restricts the other.

This is why 1b removes the write surface instead of tightening a policy: the
permissive policy is not merely loose, it is redundant with a second one.

## 3. The five requested checks

### 3.1 SECURITY DEFINER ownership and RLS

| Function | Owner | SECURITY DEFINER |
| --- | --- | --- |
| `record_analytics_event` (10-arg) | `postgres` | yes |
| `record_analytics_event` (5-arg) | `postgres` | yes |
| `track_analytics_event` | `postgres` | yes |
| `track_event` | `postgres` | yes |

`analytics_events`: owner `postgres`, `relrowsecurity = true`,
`relforcerowsecurity = false`. The owner is a superuser, so the canonical writer
bypasses RLS by ownership, not by policy. Revoking table privileges from
`authenticated` therefore cannot affect it — demonstrated in §5.

### 3.2 Effective EXECUTE privileges (measured, not read from a migration)

| Signature | anon | authenticated | service_role |
| --- | --- | --- | --- |
| `record_analytics_event(uuid,uuid,text,text,jsonb)` | no | **no** | yes |
| `record_analytics_event(uuid,…,jsonb,integer,text)` (10-arg) | no | **yes** | yes |
| `track_analytics_event(text,jsonb,uuid,uuid)` | no | no | yes |
| `track_event(text,text,jsonb,text,text)` | no | **yes** | yes |

`track_event` is authenticated-callable and inserts `staff_id`, a column the
table does not have, so every call raises:

```
track_event -> column "staff_id" of relation "analytics_events" does not exist
```

### 3.3 Search path

All four writers declare `SET search_path TO 'public', 'extensions', 'auth',
'storage', 'pg_temp'`. Explicit, not the session default, with `pg_temp` last.
`anon`, `authenticated` and `service_role` all lack `CREATE` on schema `public`,
so the leading `public` entry is not shadowable by a client.

### 3.4 Alternative write paths

Nine database functions reference `analytics_events`. Only three write:

| Writer | Verdict |
| --- | --- |
| `record_analytics_event` (10-arg) | **keep** — canonical |
| `record_analytics_event` (5-arg) | keep, service-role only |
| `track_analytics_event` | no caller; second writer; revoke |
| `track_event` | no caller; cannot succeed; revoke |

Also verified: **no triggers** on the table, **no edge function** references it,
**no frontend** insert/upsert/update/delete, and no caller of `track_event`
anywhere in `src/` or `supabase/functions/`. Direct table INSERT is therefore
genuinely unnecessary.

### 3.5 Analytics regression

The corrected payload reaches the granted overload and persists. Proven on a
production-shaped replica after 1b was applied:

```
PERSISTED | 1 | aaaaaaaa-… | 99999999-…
```

`buildAnalyticsRpcPayload` always sends all ten argument names, so the parameter
set disambiguates the overload; unused optional arguments are explicit nulls.

## 4. What the migration does

1. Drops both client INSERT policies.
2. Revokes `INSERT, UPDATE, DELETE` on the table from `authenticated`, `anon`
   and `PUBLIC`. `SELECT` is untouched.
3. Establishes writer grants explicitly — a newly created function grants
   `EXECUTE` to `PUBLIC` by default, so the intended set is stated:
   canonical 10-arg → `authenticated, service_role`; 5-arg and both duplicate
   writers → revoked from `PUBLIC, anon, authenticated`.
4. Verifies all of the above in-file and raises on any regression.

## 5. Before/after matrix (production-shaped replica, real function bodies)

| Case | Before 1b | After 1b |
| --- | --- | --- |
| direct INSERT, own business | ALLOWED | **DENIED** (permission denied for table) |
| direct INSERT, foreign business | ALLOWED | **DENIED** |
| RPC 5-arg (jsonb) | DENIED | DENIED |
| RPC 10-arg (canonical) | ALLOWED | **ALLOWED** |
| `track_event` | ERROR (staff_id) | **DENIED** (permission denied for function) |
| `track_analytics_event` | DENIED | DENIED |
| `SELECT` own events | ALLOWED | **ALLOWED** |

The replica reproduces production exactly for every row before 1b, including the
`permission denied` on the 5-arg and the `staff_id` error on `track_event`.

## 6. Transaction-failure evidence

A copy of the migration with `select 1/0;` appended, applied with
`--single-transaction -v ON_ERROR_STOP=1`:

```
exit 3
ERROR: division by zero
policies after failure: 5   (nothing dropped)
authenticated INSERT after failure: t   (nothing revoked)
```

## 7. Idempotency and rollback

- Second apply: exit 0, still zero INSERT policies.
- Rollback restores the exact prior state: 5 policies, `INSERT` granted,
  `track_event` executable. Verified on a separate database.

## 8. Regression coverage

`tests/frontend/lib/analyticsWriterContract.test.ts` (5 tests):

- the payload carries exactly the ten canonical argument names;
- unused optional arguments are explicit nulls, not omitted;
- `p_metadata` defaults to an object;
- supplied values survive;
- **every** `record_analytics_event` call site in `src/` sends the canonical set.

Negative-tested: reintroducing the five-argument literal fails the suite and
names `src/lib/analytics.tsx`; restoring it passes.

## 9. Local gates

```
tsc -b --noEmit          exit 0
npm run test:unit        1377 passed (148 files)
contract manifest        regenerated, zero diff (1205 objects)
governance               one non-blocking P2 FAIL (security.dependency)
```

`security.dependency` is the npm-audit advisory check. No dependency was changed
by this work and the lockfile is untouched, so it is pre-existing and
non-blocking.

## 10. What remains outstanding

- **Production apply of 1b** — requires explicit authorization.
- **Independent QA certification** — the verification above was performed by the
  implementing agent. Every step is reproducible from the artifacts named here,
  but an independent reviewer should re-run the matrix before production.
- **Live coverage gap for the staff-impersonation case** — no production business
  currently has two staff rows, so that case was proven on the replica only.
