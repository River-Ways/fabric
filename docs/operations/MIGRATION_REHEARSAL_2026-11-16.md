# Automation C — migration-safety rehearsal (2026-11-16)

**Candidate:** `ac47415d0a2173cb35f27fc6c0da735d28c5ee85` (`main`, depth-1 clone)
**Disposable DB:** local `postgres:15` container `avenize-rehearsal` (host port 55432;
PostgreSQL 15.20; scratch databases `rehearsal`, `reh_grants`, `reh_b5`, `reh_suites`).
A bounded `sudo dockerd` started the daemon in-sandbox; `psql 17.11` was installed via
apt (`postgresql-client`). No production contact; no production credential read;
`SUPABASE_DB_URL` deliberately not used.
**Verdict: NOT CERTIFIED** — the chain is **not idempotent** (92/466 replay failures)
and a second apply **mutates the grant surface**. Both re-confirmed **live this run**.
**Claim status: `blocked`** (terminal — this run leaves no `in_progress` claim).

Fifth run in the series with a live database (#691, #707, #711, #714 were the first
four). It reproduces the same two P0 blockers against a new candidate SHA, and
independently reproduces the P1 order-sensitive divergence (B5) on a second, separate
fresh scratch database.

## Results

| Step | Result | Class |
| --- | --- | --- |
| Provision disposable PostgreSQL 15 | PASS (15.20) | TEST-CONFIRMED |
| Shim apply (exit 0) | PASS | TEST-CONFIRMED |
| Fresh apply (466/466 clean, exit 0) | PASS | TEST-CONFIRMED |
| Idempotency replay (374 ok / 92 fail) | **FAIL** | TEST-CONFIRMED |
| Grant surface before vs after replay | **FAIL (mutated)** | TEST-CONFIRMED |
| Missing-object baseline (silent `CREATE TABLE IF NOT EXISTS` no-op) | **CONFIRMED LIVE** | TEST-CONFIRMED |
| Order-sensitive divergence (`inventory_categories`) | **CONFIRMED LIVE** | TEST-CONFIRMED |
| Prerequisites / privileges | PASS | TEST-CONFIRMED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0) | TEST-CONFIRMED |
| Approved-set SHA-256 recompute | PASS (13/13 match) | TEST-CONFIRMED |
| Validator negative controls | PASS (fail closed 0/8/5/5) | TEST-CONFIRMED |
| Guards 21 / verifier negatives 8 | PASS (0 failed) | TEST-CONFIRMED |
| Shadowed-table / repair-coverage (offline) | PASS | TEST-CONFIRMED |
| `tests/database/*.sql` suites | PARTIAL (see below) | TEST-CONFIRMED |
| GitHub Actions runner allocation | BLOCKED (`runner_id=0`, zero steps) | TEST-CONFIRMED |

## Blockers

- **B1 (P0, TEST-CONFIRMED)** — chain not idempotent: 92/466 replay failures
  (87 "already exists", 3 "cannot change return type", 1 "function name not unique",
  1 tenant-RPC closure self-assertion). #636 / #640. *Confirmed live this run.*
  No **silently destructive** re-apply was observed: every failure is fail-closed.
- **B3 (P0, TEST-CONFIRMED)** — first replay mutates the grant surface on an
  independent fresh database: `authenticated` table grants 1997 → 1943,
  `service_role` 1521 → 2225, `authenticated` function grants 707 → 593,
  `service_role` function grants 419 → 751. #636 / #640 / #645. *Confirmed live this run.*
- **B5 (P1, TEST-CONFIRMED)** — order-sensitive missing-object divergence:
  `public.inventory_categories` gains `color/description/icon` only on replay (fresh
  apply lacks them). Mechanism: the repair sorted after its creator runs before the
  creator exists, behind a `to_regclass IS NULL THEN RETURN` guard. #645.
  *Confirmed live on an independent fresh database this run.*
- **B4 (P0, UNRESOLVED)** — #614 convergence-plan provenance not independently
  reproducible — `supabase/contract/verification_report.json` is gitignored/absent.
- **CI-wiring gap (P1, SOURCE-CONFIRMED)** — `scripts/test_convergence_guards.sh` and
  `scripts/test_verifier_negatives.sh` are referenced by no workflow;
  `scripts/validate_convergence_plan.py` appears only in `paths:` filters of
  `schema-drift.yml`, never a `run:` step. #643 / #656 / #709.
- **CI runners** — GitHub Actions cannot allocate runners (`runner_id=0`, zero steps).
  No CI execution is claimed.

## Database suites (partial)

The environment contract says not to run `tests/database/*.sql` when no database is
present. A disposable database *is* present this run, and the method authorises the
suites, so they were run — bounded — on a fresh disposable database. Results are
reported honestly and not used to weaken any check.

- **CI-parity subset PASS:** `04_rls_attack_suite.sql` (exit 0), `17_money_table_write_lockdown.sql` (exit 0) — the two `.sql` suites `ci.yml` actually gates on.
- **pgTAP suites BLOCKED:** `01/02/03` fail with `function plan(integer) does not exist` — the CI shim does not provide pgTAP. Environment gap, not a chain defect.
- **Other fixture failures:** `07` (migrated tax rules = 0), `10/11/12/13` (`audit_logs_business_id_fkey` violation), `47` (`leave_types.code` NOT NULL). Attributable to shim/fixture prerequisites in a bare Postgres, not proven chain defects.

## Negative controls (validator)

| Control | Exit |
| --- | --- |
| valid pinned set | 0 |
| migration hash mutated | 8 |
| entry dropped from reviewed set | 5 |
| set reordered (same members) | 5 |

## Evidence

- `.artifacts/migration-rehearsal.json` — candidate SHA, exact commands, exit codes,
  tool versions, input SHA-256 hashes.
- Commands (all against the disposable container; `PGHOST=127.0.0.1 PGPORT=55432`):
  - `psql -f tests/database/ci_shim.sql` → exit 0
  - `python3 scripts/check_migration_apply.py` → exit 0 (466/466)
  - full-chain replay loop → 374 ok / 92 fail
  - `python3 scripts/validate_convergence_plan.py` → exit 0
  - `bash scripts/test_convergence_guards.sh` → 21/21
  - `bash scripts/test_verifier_negatives.sh` → 8/8
  - `python3 scripts/check_shadowed_table_definitions.py` → exit 0
  - `python3 scripts/check_shadowed_repair_coverage.py` → exit 0

_This report was created by an AI agent (OpenHands / Automation C) on behalf of Avenize._
