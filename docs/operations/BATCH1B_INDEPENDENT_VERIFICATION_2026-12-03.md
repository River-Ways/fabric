# Batch 1b — verification record (NOT an independent certification)

**Status: REPRODUCIBLE EVIDENCE PRODUCED BY THE IMPLEMENTING AGENT.
INDEPENDENT CERTIFICATION IS OUTSTANDING. PRODUCTION APPLY IS NOT AUTHORIZED.**

This record exists so an independent reviewer can reproduce every claim with the
commands given. It is **not** QA sign-off: the same agent wrote the migration and
ran the checks, so the reviewer must re-execute rather than adopt these results.

---

## 1. Production test residue — none

The cross-tenant probe ran inside a transaction that was rolled back. Confirmed
afterwards by scanning as the table owner (RLS bypassed), not by trusting the
rollback:

```
analytics_events where event_type/event_name in
  ('verify_1b','verify_1b_direct','verify_1b_foreign','verify_1b_anon',
   't3-impersonation','persist_check')
  -> 0 rows
beta_feedback where description like 'verify-1a%'
  -> 0 rows   (table total: 0)
```

`analytics_events` does contain 4 rows created in the preceding 24h. They are
real `page_view:` telemetry from a live user (business `e8f1fbf7…`,
user `ed275f16…`) at 10:16–10:29 UTC — `page_view:/login`, `/auth/callback`,
`/app/cockpit`, `/app/crm`. None match a probe marker. **No deletion is required
and none was performed.**

---

## 2. Production observations (measured, not inferred)

### 2.1 Ownership / SECURITY DEFINER / RLS

| Function | Owner | SECURITY DEFINER |
| --- | --- | --- |
| `record_analytics_event` (10-arg) | `postgres` | yes |
| `record_analytics_event` (5-arg) | `postgres` | yes |
| `track_analytics_event` | `postgres` | yes |
| `track_event` | `postgres` | yes |

`analytics_events`: `relrowsecurity = true`, `relforcerowsecurity = false`,
owner `postgres` (superuser) → the canonical writer bypasses RLS by ownership.

### 2.2 Effective EXECUTE (via `has_function_privilege`, all overloads)

| Signature | anon | authenticated | service_role |
| --- | --- | --- | --- |
| `record_analytics_event(uuid,uuid,text,text,jsonb)` | no | **no** | yes |
| `record_analytics_event(uuid,uuid,text,text,text,text,text,jsonb,integer,text)` | no | **yes** | yes |
| `track_analytics_event(text,jsonb,uuid,uuid)` | no | no | yes |
| `track_event(text,text,jsonb,text,text)` | no | **yes** | yes |

Table grants: `authenticated` and `service_role` hold `SELECT,INSERT,UPDATE,DELETE`;
`anon` and `authenticator` hold none. `PUBLIC` holds none.

### 2.3 Cross-tenant INSERT (the finding that justifies 1b)

As a real `authenticated` user with a real JWT subject, inside a rolled-back
savepoint:

```
direct INSERT, own business     -> ALLOWED
direct INSERT, FOREIGN business -> ALLOWED   (row id 134cb4cb-…)
```

`analytics_events_insert_own` checks only `(SELECT auth.uid()) = user_id`; it does
not constrain `business_id`. `Analytics events append` applies to `PUBLIC` and
ORs with it. Neither restricts the other.

### 2.4 The five-argument call is genuinely denied

```
record_analytics_event 5-arg with real jsonb  -> permission denied for function
record_analytics_event 10-arg                 -> succeeded
```

**Verification trap, recorded:** an earlier probe passed a *string* where the
frontend passes JSON. The 5th argument then bound to the 10-arg overload's
`p_category text`, the call resolved to the granted function, and it reported
success. The frontend sends `p_metadata: {}` as an object, which is `jsonb` and
resolves to the denied overload. Any re-probe must use a real `jsonb`.

### 2.5 Search path

All four writers: `SET search_path TO 'public','extensions','auth','storage','pg_temp'`
— explicit, `pg_temp` last. `anon`, `authenticated`, `service_role` all lack
`CREATE` on schema `public` (verified), so the leading `public` entry is not
shadowable by a client.

---

## 3. Replica results (production-shaped, real function bodies)

The table DDL, all five policies, the four writer bodies and the ACLs were
dumped from production and loaded into `postgres:15`. The replica reproduces
production **exactly** for every row before the migration:

| Case | Before 1b | After 1b |
| --- | --- | --- |
| direct INSERT, own business | ALLOWED | DENIED (permission denied for table) |
| direct INSERT, foreign business | ALLOWED | DENIED |
| RPC 5-arg (jsonb) | DENIED | DENIED |
| RPC 10-arg (canonical) | ALLOWED | **ALLOWED** |
| `track_event` | ERROR `column "staff_id" … does not exist` | DENIED (function) |
| `track_analytics_event` | DENIED | DENIED |
| SELECT own events | ALLOWED | **ALLOWED** |

Canonical writer persists after the migration:

```
PERSISTED | 1 | aaaaaaaa-… | 99999999-…
```

Note the writer stores the event name in `event_type`, not `event_name` — a
filter on the wrong column reports 0 and looks like a failure.

**Replica-fidelity trap, recorded:** the first replica reported the 5-arg as
ALLOWED because a newly created function grants `EXECUTE` to `PUBLIC` by
default. Production had revoked it. The replica had to be corrected to match
before it was trustworthy. This is why 1b now *states* the grants explicitly
instead of inheriting them.

### Atomicity, idempotency, rollback

```
failing copy (select 1/0 appended), --single-transaction
  exit 3, ERROR: division by zero
  policies after failure: 5        (nothing dropped)
  authenticated INSERT after failure: t   (nothing revoked)

second apply: exit 0, zero INSERT policies remain

rollback: policies 3 -> 5, INSERT restored, track_event executable again
```

---

## 4. Artifact consistency

Branch `fix/ci-execution-recovery`, HEAD `0fb27e65`.

```
d8a563ae…  src/lib/analytics.tsx
b10e8211…  supabase/migrations/20261203130000_analytics_write_authorization.sql
e3265f52…  docs/operations/rollback/20261203130000_analytics_write_authorization_rollback.sql
5aa6c681…  docs/operations/BATCH1B_APPROVAL_RECORD_2026-12-03.md
ddbf94ce…  tests/frontend/lib/analyticsWriterContract.test.ts
```

The approval record describes the migration as dropping both INSERT policies,
revoking client writes and stating writer grants explicitly — which matches the
file. The rollback restores the exact pre-1b state, including the permissive
policy, and says so.

**The branch is not 1b-only.** It carries 12 commits including the CI-recovery
diagnostic, contract artifacts and earlier batch records. See §6 for the one
file that must not be applied.

---

## 5. Dependency advisory disposition

`security.dependency` is a non-blocking P2 gate, but an untouched lockfile does
**not** make the advisories harmless. Production-surface audit
(`npm audit --omit=dev`): **3 advisories, 2 high, 1 low, 0 critical.**

| Package | Severity | Direct | Advisories | Fix |
| --- | --- | --- | --- | --- |
| `react-router` / `react-router-dom` | **high** | yes (`react-router-dom`) | GHSA-2rq8-3rm6-2w8f (unauthenticated DoS via unbounded route-manifest expansion *during SSR document rendering*); GHSA-qhgm-jj2j-75wj (prototype pollution via vendored turbo-stream deserializer) | ≥ 7.18.5 |
| `dompurify` | low | no (transitive) | GHSA-c6gr-qvv4-5v3f, GHSA-cg2g-xh64-v4q7, GHSA-mrv2-3pqr-j5jr | ≥ 3.4.17 |

Installed: `react-router-dom@7.18.4`. `package.json` declares `^7.18.2`, so
7.18.5 is already inside the declared range — a lockfile update, no manifest
change.

Exposure assessment:
- The DoS advisory is scoped to **SSR document rendering**. Avenize ships a
  client-only SPA (Vite build, no SSR), so that path is not present.
- The prototype-pollution advisory concerns React Router's vendored
  `turbo-stream` deserializer, used by server actions/loaders. `turbo-stream`
  is not a declared dependency and was not found in the built bundle, but this
  was not exhaustively proven for every dynamic chunk.
- `dompurify` is not a direct dependency.

**Recommendation:** patch-bump `react-router-dom` to ≥ 7.18.5 and re-run the
full gate. Do **not** close the gate finding on the grounds that files were
untouched — it stays visible until the bump lands or is formally risk-accepted.

---

## 6. Blocking finding for any future chain apply

`supabase/migrations/20261119220000_harden_beta_feedback_analytics_tenant_scope.sql`
is still on the branch, is **not** applied to production, and sorts *before*
1a and 1b. If the chain is applied it will:

1. `DROP POLICY "Beta feedback admin only"` — removing the SELECT policy that
   production currently relies on.
2. `DROP POLICY "Analytics events admin only"`.
3. Fail creating `analytics_events_insert_own_staff_business`, because it
   references `analytics_events.staff_id`, which does not exist.

Under `--single-transaction` the file rolls back; under a per-file apply it
aborts part-way. Either way it must be removed or rewritten before 1b is
applied through the chain. It is superseded by 1a + 1b.

---

## 7. What remains unproven

| Item | Status |
| --- | --- |
| Independent re-execution by another reviewer | **OUTSTANDING** |
| Production apply of 1b | NOT AUTHORIZED |
| `turbo-stream` reachability in every dynamic chunk | not exhaustively proven |
| Live two-staff impersonation case | not exercisable (no production business has two staff rows) |

## 8. Recommendation

Production-ready **as a package**, not yet certified. Before authorisation:

1. An independent reviewer reproduces §2.3 and §3 on their own connection.
2. The stale `20261119220000` migration is removed or rewritten.
3. A decision is taken on the `react-router-dom` bump (separate change).

Then 1b can be authorised as a standalone `--single-transaction` apply, with the
rollback in §3 as the revert path.
