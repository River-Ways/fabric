# Final reconciliation candidate — PostgreSQL 17.11 verification

Candidate: `reconcile/final-candidate`, based on
`origin/reconcile/pre-ads-final-certification` (`0120b363`) plus two changes:
removing the `track_event` drop from migration 111, and a `track_event`
privilege closure.

Contract: `supabase/contract/production_contract.json`, **1217 objects**,
sha256 `4de37e976c666439e2ce4c35e107f0bcf8b6b4df06726c003c2dd79481337142`.

Environment: `postgres:17`, `PostgreSQL 17.11`, isolated database, no production
connection.

## 1. Full chain converges

494 of 494 migration files applied, `ON_ERROR_STOP=1` with
`--single-transaction` per file, 0 failures.

Verifier result: **OK 1217, TOTAL 1217**, zero gaps, accounting invariant holds.

For comparison, the same chain before the migration 111 correction produced
1213/1214 on the older contract with `track_event` ABSENT.

## 2. Authorization boundaries match production

| Function | anon | authenticated | service_role | Required by owner |
|---|---|---|---|---|
| `track_event` | **false** | true | true | no anonymous execution |
| `assert_business_access` | false | true | true | internal guard |
| `account_deletion_cron_authorized` | false | **false** | true | service_role only |
| `get_public_booking_context` | true | true | true | anonymous read permitted |
| `get_public_booking_availability` | true | true | true | anonymous read permitted |

Production `track_event` is `anon=false authenticated=true service_role=true`.
Before the privilege closure the fresh build was `anon=true`, so a fresh install
granted more than production. It now matches exactly.

Account-deletion fail-closed behaviour, verified directly:

- missing secret → `false`
- invalid secret → `false`
- `authenticated` → `permission denied`

## 3. Owner-cited regression tests pass

`tests/database/49_public_booking_tenant_isolation.sql` — 9 assertions, all PASS:
anon holds no table privilege on the booking surface; anon direct read of
`services` denied; cross-tenant public policies retired; booking context returns
only the named tenant's services; availability rejects an over-wide window;
availability scoped to the named business; anonymous booking writes only through
the SECURITY DEFINER RPC; an authenticated member reads their own tenant's
services and no others; the stale three-argument overload is ambiguous.

`tests/database/50_account_deletion_cron_authorization.sql` — PASS:
the scheduler authenticates via a Vault-backed header secret and fails closed.

## 4. The bounded apply set deletes no contract object

29 migrations. 12 `DROP FUNCTION` statements; 11 recreate the function in the
same file. The one that does not is
`zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql`, which drops the
stale 3-argument `save_meeting_decision` overload — the signature the contract
records as drift. The correct 4-argument signature survives, confirmed present
in the composed build.

## 5. A false failure found and corrected in the rehearsal itself

The first run of test 49 failed:

```
ERROR: FAIL: tenant A member could not read their own service (RLS regression)
```

This was **not** an application defect. The rehearsal's `auth.uid()` shim read
only `request.jwt.claim.sub`, while the test sets `request.jwt.claims`. Real
Supabase accepts both:

```sql
coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''),
         (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'))
```

The shim was unfaithful, so every test using the modern claims form
authenticated as nobody. Replacing the shim with the production definitions
(verbatim, from a read-only `pg_get_functiondef` query) made all 9 assertions
pass.

`scripts/rehearsal_supabase_auth_shim.sql` now carries the production
definitions. An unfaithful shim is a certification risk in both directions: it
can hide a real defect, or invent one.

## Scope limits

This certifies catalog convergence, per-file transaction semantics and the
authorization boundaries above. It does **not** certify RLS behaviour under
concurrent real tenants, Paystack live payment, Cloudflare production
verification, or a production-derived data restore (CL-21). Those remain open.
