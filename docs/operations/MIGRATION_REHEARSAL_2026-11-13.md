# Automation C — migration-safety rehearsal (2026-11-13)

**Candidate:** `fd451b4a285ed78f9ecb087201a02ee438704b85` (`main`, depth-1 clone)
**Disposable DB:** local `postgres:15` container (`avenize-rehearsal`, host port 55432,
scratch databases `avenize_reh3`, `avenize_reh4_fresh`, `avenize_reh_missing`;
PostgreSQL 15.20). The Docker CLI was present and a bounded `sudo -n dockerd` started
the daemon in-sandbox; `psql` was supplied by the postgres image (no client package is
installable here). No production contact; no production credential read.
`SUPABASE_DB_URL` was deliberately **not** read or used.
**Verdict: NOT CERTIFIED** — the chain is **not idempotent** (92/466 replay failures)
and a second apply **mutates the grant surface**. Both were re-confirmed **live this
run** against this candidate; nothing is carried forward from a prior run.
**Claim status: `blocked`** (terminal — this run leaves no `in_progress` claim).

Fourth run in the series with a live database (#691, #707, #711 were the first three).
It independently reproduces the same two P0 blockers against a new candidate SHA, and
independently reproduces the P1 order-sensitive divergence (B5) on a second, separate
fresh scratch database.

## Results

| Step | Result | Class |
| --- | --- | --- |
| Probe for database / provision disposable PostgreSQL 15 | PASS (15.20) | TEST-CONFIRMED |
| Shim apply (`tests/database/ci_shim.sql`, exit 0) | PASS | TEST-CONFIRMED |
| Fresh apply (`python3 scripts/check_migration_apply.py`, 466/466, exit 0) | PASS | TEST-CONFIRMED |
| Idempotency replay (374 ok / 92 fail) | **FAIL** | TEST-CONFIRMED |
| Grant surface fresh vs replayed | **FAIL (mutated)** | TEST-CONFIRMED |
| Missing-object baseline (silent `CREATE TABLE IF NOT EXISTS` no-op) | **CONFIRMED** | TEST-CONFIRMED |
| Order-sensitive divergence (`inventory_categories`, independent fresh DB) | **CONFIRMED** | TEST-CONFIRMED |
| Prerequisites / privileges (extensions, roles, grants) | PASS | TEST-CONFIRMED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0) | TEST-CONFIRMED |
| Approved-set SHA-256 recompute | PASS (13/13 match) | TEST-CONFIRMED |
| Validator negative controls NC-0/A/B/C/D/E | PASS (fail closed 0/8/5/5/8/7) | TEST-CONFIRMED |
| Convergence guards (`test_convergence_guards.sh`) | PASS (21 / 0 failed) | TEST-CONFIRMED |
| Verifier negatives (`test_verifier_negatives.sh`) | PASS (8 / 0 failed) | TEST-CONFIRMED |
| Shadowed-table definitions (offline) | PASS | TEST-CONFIRMED |
| Shadowed repair coverage (offline) | PASS (330 == 330) | TEST-CONFIRMED |
| `tests/database/*.sql` suites | BLOCKED (not run per env contract) | BLOCKED |
| GitHub Actions runner allocation | BLOCKED (`runner_name=''`, zero steps) | TEST-CONFIRMED |

## Idempotency replay breakdown (92/466)

| Category | Count |
| --- | --- |
| `policy ... already exists` | 74 |
| `relation ... already exists` | 10 |
| `type ... already exists` | 3 |
| `cannot change ... function` (signature/return) | 3 |
| `function name ... is not unique` | 1 |
| tenant rpc closure failed | 1 |

Representative verbatim errors:

```
001_initial_schema.sql: ERROR:  relation "businesses" already exists
002_frontend_compat.sql: ERROR:  policy "Projects same business" for table "projects" already exists
010_accounting.sql: ERROR:  type "account_type" already exists
zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:260: ERROR:  tenant rpc
  closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts
  p_business_id without a membership guard
```

The last item is notable: a **closure** migration (designed to be idempotent) fails on
replay because an earlier migration's `CREATE OR REPLACE` re-introduces the unguarded
RPC after the closure already ran.

## Grant surface: fresh vs replayed (`avenize_reh3`)

| Metric | Fresh | Replayed | Delta |
| --- | --- | --- | --- |
| policies | 1093 | **1091** | -2 |
| tables with RLS on | 543 | 543 | 0 |
| `anon` table grants | 16 | 16 | 0 |
| `authenticated` table grants | 1997 | **1943** | -54 |
| `service_role` table grants | 1521 | **2225** | +704 |
| `authenticated` function grants | 707 | **593** | -114 |

A second apply is not a no-op for the privilege surface: `authenticated` loses 54 table
grants and 114 function grants, and `service_role` gains 704 table grants.

## Missing-object scenario

An existing table declared with `CREATE TABLE IF NOT EXISTS` is a silent no-op and
never adds the missing columns. Rehearsed with a controlled fixture
(`demo_widgets(id,name)`; apply `CREATE TABLE IF NOT EXISTS demo_widgets(id,name,
category,created_at)`): `category`/`created_at` are **not** created, and
`ALTER TABLE ADD COLUMN IF NOT EXISTS` is the working repair path (verified: columns
present after the ALTER).

Live repo manifestation, independently reproduced on a second fresh scratch database
(`avenize_reh4_fresh`):

| State | `public.inventory_categories` columns |
| --- | --- |
| Fresh apply | `id,business_id,name,parent_id,created_at,updated_at` |
| After replay | `id,business_id,name,parent_id,created_at,updated_at,color,description,icon` |

`color/description/icon` only ever land on replay — an order-sensitive divergence
between the `20261008200500` repair and the later `CREATE TABLE IF NOT EXISTS`.
**Mechanism (SOURCE-CONFIRMED):** `20261008200500_shadowed_column_repair.sql` repairs
`inventory_categories` behind `IF to_regclass('public.inventory_categories') IS NULL THEN
RETURN`, and sorts at position 403 — **before** its creator
`998_create_all_missing_tables.sql` at position 420. On a fresh apply the table does not
exist yet, so the repair is a permanent no-op; on replay the table exists, so the columns
land.

## Blockers

- **B1 (P0, TEST-CONFIRMED)** — chain is not idempotent: 92/466 replay failures. #636 / #640.
- **B3 (P0, TEST-CONFIRMED)** — replay mutates the grant surface (table above). #636 / #640.
- **B5 (P1, TEST-CONFIRMED)** — order-sensitive missing-object divergence: `public.inventory_categories` gains `color/description/icon` only on replay. #645.
- **B4 (P0, UNRESOLVED)** — #614 convergence-plan provenance is not independently reproducible: `supabase/contract/verification_report.json` is gitignored/absent.
- **CI-wiring gap (P1, SOURCE-CONFIRMED)** — `scripts/test_convergence_guards.sh` and `scripts/test_verifier_negatives.sh` are referenced by no workflow; `scripts/validate_convergence_plan.py` appears only in `paths:` filters of `schema-drift.yml`, never a `run:` step. #643 / #656.
- **CI runners (P1, TEST-CONFIRMED)** — GitHub Actions cannot allocate runners (`runner_name=''`, zero steps, `conclusion=failure`) = infrastructure BLOCKED. No CI execution is claimed.

## Evidence

- `.artifacts/migration-rehearsal.json` — candidate SHA, exact commands, exit codes, tool versions, input hashes.
- Commands: `python3 scripts/check_migration_apply.py`; `python3 scripts/validate_convergence_plan.py`; `bash scripts/test_convergence_guards.sh`; `bash scripts/test_verifier_negatives.sh`.
- The disposable container is destroyed when the run ends.

Generated by Automation C (OpenHands agent) on behalf of Avenize.
