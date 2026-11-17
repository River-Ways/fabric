# Migration-safety rehearsal — 2026-11-17

**Automation:** C — Database and migration safety rehearsal
**Candidate:** `ac47415d0a2173cb35f27fc6c0da735d28c5ee85` (`main`, depth-1 clone)
**Disposable DB:** local `postgres:15` container `avenize-rehearsal` (host port 55432;
PostgreSQL 15.20; scratch DBs `rehearsal`, `reh_grants`, `reh_missing`). A bounded
`sudo dockerd` started the daemon in-sandbox; `psql 17.11` installed via apt.
**No production contact.** No migration and no approved plan edited. `SUPABASE_DB_URL`
deliberately never read or used. The disposable container was destroyed after the run.

**Verdict: NOT CERTIFIED** — the chain is **not idempotent** (92/466 replay failures),
a second apply **mutates the grant surface**, and the silent
`CREATE TABLE IF NOT EXISTS` no-op is **confirmed live**. All three re-confirmed on a
new candidate SHA this run, not carried forward.

**Claim status: `blocked`** (terminal — this run leaves no `in_progress` claim).

## Results

| Step | Result | Class |
| --- | --- | --- |
| Provision disposable PostgreSQL 15 | PASS (15.20) | TEST-CONFIRMED |
| Shim apply (exit 0) | PASS | TEST-CONFIRMED |
| Fresh apply (466/466 clean, exit 0) | PASS | TEST-CONFIRMED |
| Idempotency replay (374 ok / 92 fail) | **FAIL** | TEST-CONFIRMED |
| Grant surface before vs after replay | **FAIL (mutated)** | TEST-CONFIRMED |
| Missing-object baseline (silent no-op) | **CONFIRMED LIVE** | TEST-CONFIRMED |
| Order-sensitive divergence (`inventory_categories`) | **CONFIRMED LIVE** | TEST-CONFIRMED |
| Prerequisites / privileges | PASS | TEST-CONFIRMED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0, 13/13 sha256) | TEST-CONFIRMED |
| Negative controls (drop / reorder / hash / inject) | PASS (fail closed 5/5/8/5/8) | TEST-CONFIRMED |
| Guards harness (`test_convergence_guards.sh`) | PASS (21 / 0) | TEST-CONFIRMED |
| Verifier negatives (`test_verifier_negatives.sh`) | PASS (8 / 0) | TEST-CONFIRMED |
| Offline shadowed-table / repair-coverage | PASS | TEST-CONFIRMED |
| `tests/database/*.sql` suites | BLOCKED (not run per environment contract) | BLOCKED |
| GitHub Actions runner allocation | BLOCKED (`runner_id=0`, zero steps) | TEST-CONFIRMED |

## Blockers (reported, not repaired)

1. **B1 (P0, TEST-CONFIRMED)** — chain is **not idempotent**: 92/466 replay failures
   (87 `already exists`, 3 `cannot change return type`, 1 `function name not unique`,
   1 tenant-RPC closure self-assertion). #636 / #640. No silently destructive re-apply
   was observed; every failure is fail-closed.
2. **B2 (P0, TEST-CONFIRMED)** — a second apply **mutates the grant surface** on an
   independent fresh database: `authenticated` table grants 1997 → 1943,
   `service_role` 1521 → 2225, `authenticated` routine grants 707 → 593,
   `service_role` 419 → 751. #636 / #640 / #645.
3. **B3 (P0, TEST-CONFIRMED)** — silent `CREATE TABLE IF NOT EXISTS` no-op: a later
   redeclaration of an existing table never adds the missing column (probe reproduced
   live; documented case `notification_preferences`). #645.
4. **B5 (P1, TEST-CONFIRMED)** — order-sensitive divergence: `public.inventory_categories`
   gains `color/description/icon` only on replay, not on a clean apply. #645.
5. **B4 (P0, UNRESOLVED)** — convergence-plan provenance not independently reproducible
   (`supabase/contract/verification_report.json` gitignored/absent). #614.
6. **CI-wiring gap (P1, SOURCE-CONFIRMED)** — no `run:` step in `.github/workflows/`
   invokes `scripts/test_convergence_guards.sh` or `scripts/test_verifier_negatives.sh`;
   `scripts/validate_convergence_plan.py` appears only in `paths:` filters of
   `schema-drift.yml`. `scripts/check_migration_apply.py` **is** wired in `ci.yml`.
   #643 / #656 / #709.
7. **CI runners (P1, TEST-CONFIRMED)** — GitHub Actions cannot allocate runners
   (`runner_id=0`, zero steps, `conclusion=failure`). Infrastructure BLOCKED, never PASS.
   No CI execution is claimed; no billing change attempted.

## Evidence

- `.artifacts/migration-rehearsal.json` (force-added; candidate SHA, exact commands,
  exit codes, tool versions, input SHA-256 hashes, per-class failure counts)
- `docs/operations/MIGRATION_REHEARSAL_2026-11-17.md` (this file)

No migration was edited to make the chain apply. No check was reported as PASS without
execution. This report is fresh-probe evidence, not reconstructed from the plan it
validates.

_This report was created by an AI agent (OpenHands / Automation C) on behalf of Avenize._
