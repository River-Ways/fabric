# Migration-safety rehearsal — 2026-11-14

Automation C (database and migration safety rehearsal). **No production contact.**
Disposable `postgres:15` container only, destroyed after the run.

- Candidate SHA: `ac47415d0a2173cb35f27fc6c0da735d28c5ee85` (main, depth-1 clone)
- Database: PostgreSQL 15.20 (Debian 15.20-1.pgdg13+1), `postgres:15` image
- Verdict: **NOT CERTIFIED** · claim status: `blocked`
- Evidence: `.artifacts/migration-rehearsal.json`

| Step | Result | Class |
| --- | --- | --- |
| 2 chain apply (fresh disposable DB) | PASS — 466/466 cleanly | TEST-CONFIRMED |
| 3 idempotency replay (2nd apply) | **FAIL** — 374 ok / 92 fail | TEST-CONFIRMED |
| 4 missing-object baseline (`CREATE TABLE IF NOT EXISTS`) | **CONFIRMED** — silent no-op | TEST-CONFIRMED |
| 5 prerequisites / privileges | PASS — ext+roles present; 543/543 tables RLS on | TEST-CONFIRMED |
| 6 scope match (proposed == approved) | PASS — 13 == 13, order + sha256 match | TEST-CONFIRMED |
| 7 negative controls (reorder/drop/mutate) | PASS — all fail closed | TEST-CONFIRMED |
| convergence guards | PASS — 21/0 | TEST-CONFIRMED |
| verifier negatives | PASS — 8/0 | TEST-CONFIRMED |
| `tests/database/*.sql` suites | BLOCKED — not run per environment contract | BLOCKED |
| GitHub Actions runner | BLOCKED — runner_id=0, zero steps | BLOCKED |

## Blockers (reported, not repaired)

1. **Chain is not idempotent.** A second apply of the same chain fails on 92/466
   migrations (87 "already exists", 3 return-type change, 1 function-not-unique,
   1 tenant RPC closure) and mutates the privilege surface: `service_role` table
   grants +704, `authenticated` grants −54, policies −2. Reproduced identically
   across runs — a pre-existing defect, not introduced by this candidate.
2. **Missing-object silent no-op confirmed.** An existing table declared with
   `CREATE TABLE IF NOT EXISTS` never gains its missing columns
   (`AFTER_IF_NOT_EXISTS=id,name`); `ALTER TABLE ADD COLUMN IF NOT EXISTS` repairs
   (`AFTER_ALTER=id,name,category,created_at`).

The chain is the artifact under test, not the thing to fix — no migration and no
approved plan was edited. No plan → report → plan reconstruction was performed.
