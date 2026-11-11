# Automation C — migration-safety rehearsal (2026-11-11)

**Candidate:** `f058729da6e6ea8b010dc10d445b887e123dc591` (`main`, depth-1 clone)
**Disposable DB:** local `postgres:15` container (`avenize-rehearsal`, host port 55432,
scratch db `avenize_reh2`, PostgreSQL 15.19). The Docker CLI was present and a bounded
`sudo dockerd` started the daemon in-sandbox. `psql` was supplied by the postgres
image (no client package is installable here). No production contact; no production
credential read.
**Verdict: NOT CERTIFIED** — the chain is **not idempotent** (92/466 replay failures)
and a second apply **mutates the grant surface**. Both were re-confirmed **live this
run**; nothing is carried forward from a prior run.
**Claim status: `blocked`** (terminal — this run leaves no `in_progress` claim).

This is the second run in the series with a live database (the first was #691). It
independently reproduces the same two P0 blockers against the same candidate SHA.

## Results

| Step | Result | Class |
| --- | --- | --- |
| Provision disposable PostgreSQL 15 | PASS (15.19) | TEST-CONFIRMED |
| Shim apply (`tests/database/ci_shim.sql`, exit 0) | PASS | TEST-CONFIRMED |
| Fresh apply (`python3 scripts/check_migration_apply.py`, 466/466, exit 0) | PASS | TEST-CONFIRMED |
| Instrumented fresh apply (per-step exit codes, 0 failures) | PASS | TEST-CONFIRMED |
| Idempotency replay (374 ok / 92 fail) | **FAIL** | TEST-CONFIRMED |
| Grant surface fresh vs replayed | **FAIL (mutated)** | TEST-CONFIRMED |
| Missing-object baseline (silent `CREATE TABLE IF NOT EXISTS` no-op) | **CONFIRMED** | TEST-CONFIRMED |
| Prerequisites / privileges | PASS | TEST-CONFIRMED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0) | TEST-CONFIRMED |
| Approved-set SHA-256 recompute | PASS (13/13 match) | TEST-CONFIRMED |
| Validator negative controls NC-A/B/C/D/F | PASS (fail closed 8/5/5/8/7) | TEST-CONFIRMED |
| Convergence guards (`test_convergence_guards.sh`) | PASS (21 / 0 failed) | TEST-CONFIRMED |
| Verifier negatives (`test_verifier_negatives.sh`) | PASS (8 / 0 failed) | TEST-CONFIRMED |
| Shadowed-table definitions (offline) | PASS | TEST-CONFIRMED |
| `tests/database/*.sql` suites | BLOCKED (not run per env contract) | BLOCKED |
| GitHub Actions runner allocation | BLOCKED (`runner_id=0`, zero steps) | TEST-CONFIRMED |

## Idempotency replay breakdown (92/466)

| Category | Count |
| --- | --- |
| `policy ... already exists` | 73 |
| `relation ... already exists` | 11 |
| `type ... already exists` | 3 |
| `cannot change ... function` (signature/return) | 3 |
| `function name ... is not unique` | 1 |
| `tenant rpc closure failed` | 1 |

Representative verbatim errors:

```
001_initial_schema.sql: ERROR:  relation "businesses" already exists
002_frontend_compat.sql: ERROR:  policy "Projects same business" for table "projects" already exists
010_accounting.sql: ERROR:  type "account_type" already exists
```

## Grant surface: fresh vs replayed

| Metric | Fresh (`postgres`) | Replayed (`avenize_reh2`) |
| --- | --- | --- |
| policies | 1124 | 1124 |
| tables with RLS on | 543 | 543 |
| `anon` table grants | 16 | 16 |
| `authenticated` table grants | 1997 | **1943** |
| `service_role` table grants | 1521 | **2225** |
| `authenticated` function grants | 707 | **593** |

A second apply is not a no-op for the privilege surface: `authenticated` loses 54
grants, `service_role` gains 704, and `authenticated` loses 114 function grants.

## Missing-object scenario

An existing table declared with `CREATE TABLE IF NOT EXISTS` is a silent no-op and
never adds the missing columns. Rehearsed with a controlled fixture
(`demo_widgets(id,name)`; apply `CREATE TABLE IF NOT EXISTS demo_widgets(id,name,
category,created_at)`): `category`/`created_at` are **not** created, and
`ALTER TABLE ADD COLUMN IF NOT EXISTS` is the working repair path.

Live repo manifestation: `public.inventory_categories` has columns
`business_id,created_at,id,name,parent_id,updated_at` on a fresh apply but
`business_id,color,created_at,description,icon,id,name,parent_id,updated_at` after
replay — the `color/description/icon` columns only ever land on replay (an
order-sensitive divergence between the `20261008200500` repair and the later
`CREATE TABLE IF NOT EXISTS`).

## Blockers

- **B1 (P0, TEST-CONFIRMED)** — chain is not idempotent: 92/466 replay failures. #636 / #640.
- **B3 (P0, TEST-CONFIRMED)** — replay mutates the grant surface (table above). #636 / #640.
- **B5 (P1, TEST-CONFIRMED)** — order-sensitive missing-object divergence: `public.inventory_categories` gains `color/description/icon` only on replay. #645.
- **B2 (P0, INFERRED)** — `public.user_xp` anon grants are broad (`DELETE,INSERT,REFERENCES,SELECT,TRIGGER,TRUNCATE,UPDATE`) in **both** fresh and replayed states; the exposure is standing, not replay-induced. #645.
- **B4 (P0, UNRESOLVED)** — #614 convergence-plan provenance is not independently reproducible: `supabase/contract/verification_report.json` is gitignored/absent.
- **CI-wiring gap (P1, SOURCE-CONFIRMED)** — `scripts/test_convergence_guards.sh` and `scripts/test_verifier_negatives.sh` are referenced by no workflow; `scripts/validate_convergence_plan.py` appears only in `paths:` filters of `schema-drift.yml`, never a `run:` step. #643 / #656.
- **CI runners** — GitHub Actions cannot allocate runners (`runner_id=0`, zero steps). No CI execution is claimed.

## Evidence

- `.artifacts/migration-rehearsal.json` — candidate SHA, exact commands, exit codes, tool versions, input hashes.
- Commands: `bash scripts/test_convergence_guards.sh`; `python3 scripts/validate_convergence_plan.py`; `python3 scripts/check_migration_apply.py`.

Generated by Automation C (OpenHands agent) on behalf of Avenize.
