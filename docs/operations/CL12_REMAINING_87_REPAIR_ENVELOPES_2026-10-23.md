# CL-12 — extend the proven 13-table method to the remaining 87 missing identities

**DRAFT engineering specification — not a migration, not production authorization, not a claim that 100/100 package functionality is ready.**  
**Target:** Avenize project `kgsgqvatyleetyquffya`; candidate PR #594 `a363287574c45beaeae7f923ddb9fae15310acdb`.  
**Scope:** 100 confirmed MISSING objects (43 tables, 56 functions, one view). The separate 109 `UNREACHABLE` (99 functions, 10 buckets) are **not** counted missing; classify by catalog/Storage metadata separately.

## Certified building block versus whole-package state

The owner reports a 13-table PG17 exercise that initially failed `tests/database/40_cl12_table_rls_intent.sql` on the missing admin SELECT policy of `feature_adoption`, then passed after narrow extraction of that policy, its `has_business_role(uuid,text[])` dependency and the compatible `log_platform_error` routine. Reported non-superuser behavior: owner 1 row, staff 0, cross-tenant owner 0, deny-all `budget_allocations` INSERT rejected with RLS error; **4/4**. These are **owner-executed tests**, not independently repeated from this repo branch.

**Privilege-context trap requiring reconciliation:** Test 40 ALSO requires `has_table_privilege('authenticated', 'public.budget_allocations', 'INSERT') = false`. A direct `SET ROLE authenticated` INSERT cannot reach the RLS `WITH CHECK` layer unless the underlying table grant is present. If both tests were run unchanged in the *same* grant state, they conflict. The test evidence must record whether temporary GRANTs, roles or sessions changed between checks. Do not label the resulting error as proof of RLS under a role lacking table privilege.

To make that explicit, `tests/database/41_cl12_rls_restricted_write_negative.sql` is now a **transaction-rolled-back, opt-in, isolated-PG17-only** negative control. It verifies no baseline INSERT grant, temporarily grants only INSERT to `authenticated`, confirms `SET LOCAL ROLE authenticated`, attempts the insert, demands SQLSTATE 42501 *with the RLS error text*, and rolls back the grant. Re-run Test 40 **afterward** to confirm the original deny-direct-grants posture survived. An RLS SELECT returning 0 without a seeded visible positive row cannot prove the policy is correct.

## Every remaining target must carry a reviewed repair envelope

For **each of the remaining 87** confirmed MISSING identities (30 tables, 56 functions, one view), the extractor must emit a *reviewed* object record with:

| Field | Required verification |
|---|---|
| Exact object identity | Kind, schema, name and, for function overloads, **all expected identity arguments**. Never assume `CREATE OR REPLACE` with different args replaces the old function |
| Source and owner | Canonical definer SHA-256, proposed forward-repair SQL SHA-256, intended owner and `SECURITY DEFINER`/invoker mode |
| Dependencies | Named tables, functions, columns, views, triggers, roles, extensions and ordering; no nonexistent helper or optional extension silently masked |
| RLS and ACL | Per-table policy **intent** (member read, admin read, restricted server-only, public token), grants for `anon`, `authenticated`, service/admin roles; constraints `USING`/`WITH CHECK`, owner/FORCE RLS |
| Behavioral evidence | For a client path: seeded own-business allowed operation, cross-business denied operation, lower-role denial, explicit unauthorized write, and no privilege-bypass shortcuts. For an internal-only path: deny browser access plus a permitted server/RPC operation with intended persistence |
| Schema/data integrity | Real column names/types/NOT NULL/backfill policy, FK/index/trigger coverage, idempotency on repeated/retried execution, no fabricated values or unrelated rewrites |
| Run provenance | Full source branch+commit, exact reviewed plan hash/file checksums, live-probe capture method, PostGIS-capable populated PG17 replica, role grants snapshot before/after, test SQL/output fingerprint, no-rows-lost and zero unresolved dependencies |

The result must be checked against the **100 identity keys**. Do not allow the extractor to count a table created but denied to its legitimate role as fully functional; do not relax an intentionally restricted table merely to make count/policy checks green.

## New exact-identity post-apply gate

`scripts/generate_cl12_catalog_postapply_gate.py` consumes the **fresh confirmed-MISSING JSON** and the full `supabase/contract/production_contract.json`. It emits a **PG17 SQL assertion file only**, not a migration. It checks exact table/view kinds and RLS-on for tables; for functions it uses `pg_get_function_identity_arguments()` (including parameter names) and verifies expected overload counts. This catches the common `CREATE OR REPLACE` accident of adding a mismatched overload. It refuses missing manifest signatures, duplicate identities and wrong project reports, and excludes the 109 unknowns. Example:

```bash
# Compute actual SHA-256 for both inputs; pin the exact source commit.
sha256sum /secure/live-verification.json supabase/contract/production_contract.json

python3 scripts/generate_cl12_catalog_postapply_gate.py \
  --verification /secure/live-verification.json \
  --contract supabase/contract/production_contract.json \
  --project-ref kgsgqvatyleetyquffya \
  --source-commit <exact-full-40-character-repository-sha> \
  --verification-sha256 <actual-64-character-verification-sha256> \
  --contract-sha256 <actual-64-character-contract-sha256> \
  --output /secure/pg17-catalog-postapply.sql

# PG17 replica only, AFTER applying the proposed plan:
psql -v ON_ERROR_STOP=1 "$REPLICA_DB_URL" \
  -f /secure/pg17-catalog-postapply.sql

# ACL snapshot before the temporary RLS-grant test, as replica:
psql -v ON_ERROR_STOP=1 "$REPLICA_DB_URL" \
  -f tests/database/40_cl12_table_rls_intent.sql

psql -v ON_ERROR_STOP=1 "$REPLICA_DB_URL" \
  -c "SET cl12.isolated_replica = 'on'" \
  -f tests/database/41_cl12_rls_restricted_write_negative.sql

# Recheck baseline grants after rollback:
psql -v ON_ERROR_STOP=1 "$REPLICA_DB_URL" \
  -f tests/database/40_cl12_table_rls_intent.sql
```

**Limitations:** This generator currently compares the canonical contract's identity-argument text *exactly* to PostgreSQL rendering; type aliases such as `int4` vs `integer` can conservatively flag a mismatch. Do not weaken the check by stripping identifiers or overlooking overloads. Review/normalize aliases with provenance if they arise. The SQL gate does **not** prove function body security, ACL parity, RLS effectiveness, real customer data safety, Edge deployments, disaster recovery or runtime paths. Full non-superuser transaction and read/write tests still follow.

## Execution order

1. Persist the owner's 100-object identity map and 24-file hazard analysis **outside /tmp** (they are not present on this GitHub branch). Reconcile it with the manifest and code-level SQL, including function argument lists.
2. Complete safe forward repairs in dependency order, **one review envelope per object**; do not blindly include all 58 original migrations, and especially never wholesale replay `998_create_all_missing_tables.sql`.
3. Rehearse on the actual post-apply **populated/ACL-faithful** PG17/PostGIS database; require the generated exact catalog test and object-specific behavioral tests for all 100, including the 13 proven in isolation. Test RLS through non-bypass client roles.
4. Resolve PR #602 audit storage/anon writer, PR #604 tenant authorization, invoice/journal actor-ID P0, portal CRM/portal invitations (#609), and runtime dependencies (#608) on a **single pinned source commit and reviewed manifest**. Verify all function grants against production.
5. Obtain an independently encrypted off-project **CL-21 isolated restore**, explicit owner production-write approval, production post-apply contract verification, and the real Paystack lifecycle **last**.

**Current decision: CL-12 OPEN P0; CL-21 OPEN P1; PAID ADS NO-GO. Nothing applied in production.**
