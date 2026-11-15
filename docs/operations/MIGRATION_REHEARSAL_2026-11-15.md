# Automation C — Migration-safety rehearsal (2026-11-15)

Read-only rehearsal of the migration chain on a **disposable** `postgres:15`
container. **No production contact**; no migration, no approved plan edited, no
production credential read (`SUPABASE_DB_URL` deliberately unused).

- Candidate SHA: `ac47415d0a2173cb35f27fc6c0da735d28c5ee85` (`main`, depth-1 clone)
- Database: PostgreSQL 15.20 (`postgres:15` image); scratch DB `avenize_reh`; container destroyed after the run
- Verdict: **NOT CERTIFIED** · claim `blocked`

This is an **independent re-confirmation** on the same candidate SHA as the
2026-11-14 rehearsal (PR #732). `main` has not advanced, so the result is
unchanged; the two P0 blockers were re-observed live this run, not carried
forward.

## Results

| Step | Result | Class |
| --- | --- | --- |
| 1 provision disposable PostgreSQL 15 | PASS (15.20) | TEST-CONFIRMED |
| 2 shim apply (exit 0) | PASS | TEST-CONFIRMED |
| 2 fresh apply (466/466 clean, exit 0) | PASS | TEST-CONFIRMED |
| 3 idempotency replay (374 ok / 92 fail) | **FAIL** | TEST-CONFIRMED |
| 3 grant surface before vs after replay | **FAIL (mutated)** | TEST-CONFIRMED |
| 4 missing-object baseline (silent `CREATE TABLE IF NOT EXISTS` no-op) | **CONFIRMED LIVE** | TEST-CONFIRMED |
| 5 prerequisites / privileges | PASS | TEST-CONFIRMED |
| 6 scope match (`validate_convergence_plan.py`) | PASS (exit 0) | TEST-CONFIRMED |
| 6 approved-set SHA-256 recompute | PASS (13/13 match) | TEST-CONFIRMED |
| 7 negative controls NC1–NC5 | PASS (fail closed 8/5/5/8/5) | TEST-CONFIRMED |
| 7 guards harness (`test_convergence_guards.sh`) | PASS (21 / 0) | TEST-CONFIRMED |
| offline shadowed-table / repair-coverage | PASS | TEST-CONFIRMED |
| order-sensitive divergence (`inventory_categories`) | **CONFIRMED LIVE** | TEST-CONFIRMED |
| `tests/database/*.sql` suites | BLOCKED (not run per environment contract) | BLOCKED |
| GitHub Actions runner allocation | BLOCKED (`runner_id=0`, zero steps) | TEST-CONFIRMED |

## Blockers

- **B1 (P0, TEST-CONFIRMED)** — chain is not idempotent: 92/466 replay failures
  (74 policy, 12 relation, 4 trigger, 3 type, 3 function return-type). #636 / #640.
  *Confirmed live this run.*
- **B2 (P0, TEST-CONFIRMED)** — replay mutates the grant surface:
  `authenticated` table grants 1997 → 1943, `service_role` 1521 → 2225,
  `authenticated` routine grants 707 → 593. #636 / #640. *Confirmed live this run.*
- **B3 (P0, TEST-CONFIRMED)** — silent `CREATE TABLE IF NOT EXISTS` no-op: a later
  redeclaration never adds the missing column (probe reproduced live).
- **B4 (P1, SOURCE-CONFIRMED)** — `scripts/test_convergence_guards.sh` and
  `scripts/validate_convergence_plan.py` are listed only in `schema-drift.yml`
  path filters; neither is invoked in any blocking CI `run:` step. The guards run
  only on the manual apply path, so a contract violation can merge before the
  guard runs. #709 / #730.
- **B5 (P1, TEST-CONFIRMED)** — order-sensitive missing-object divergence:
  `public.inventory_categories` gains `color/description/icon` only on replay
  (fresh apply lacks them). The repair runs before its creator in filename order.

## Honest gaps

- `tests/database/*.sql` suites were not run (they need the disposable DB and the
  environment contract reserves them). Recorded BLOCKED, never PASS.
- GitHub Actions cannot allocate runners on this account: the `Migrations Apply
  Clean` job shows `runner_id=0`, zero steps → infrastructure BLOCKED, not PASS.
- No production evidence exists in this environment and none was invented.

## Reproduction

```bash
git clone --depth 1 https://github.com/akinsify00511-cpu/fabric.git /workspace/fabric
git -C /workspace/fabric rev-parse HEAD   # ac47415d0a2173cb35f27fc6c0da735d28c5ee85
sudo -n dockerd > /tmp/docker.log 2>&1 &
sudo docker run -d --name avenize-rehearsal \
  -e POSTGRES_PASSWORD=postgres -e POSTGRES_USER=postgres -e POSTGRES_DB=avenize_reh \
  -p 55432:5432 -v /workspace/fabric:/workspace/fabric postgres:15
# shim, then the full chain twice (fresh + replay), then grants before/after
sudo docker exec avenize-rehearsal psql -U postgres -d avenize_reh -v ON_ERROR_STOP=1 \
  -f /workspace/fabric/tests/database/ci_shim.sql
for m in $(ls /workspace/fabric/supabase/migrations/*.sql | sort); do
  sudo docker exec avenize-rehearsal psql -U postgres -d avenize_reh -v ON_ERROR_STOP=1 -f "$m"
done   # 466/466 clean
for m in $(ls /workspace/fabric/supabase/migrations/*.sql | sort); do
  sudo docker exec avenize-rehearsal psql -U postgres -d avenize_reh -v ON_ERROR_STOP=1 -f "$m"
done   # 92 fail
sudo docker rm -f avenize-rehearsal
```

Artifact: `.artifacts/migration-rehearsal.json`.

---

*This report was produced by an AI agent (OpenHands) on behalf of the repository
owner. No production contact, no merge.*
