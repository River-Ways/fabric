# Migration-safety rehearsal — 2026-11-09 (Automation C)

**Candidate:** `f058729da6e6ea8b010dc10d445b887e123dc591` (`main`, depth-1 clone)
**Disposable DB:** none available in this sandbox — `psql`/`pg_isready` are absent
(exit 127) and there is no Docker daemon (`/var/run/docker.sock` absent; a bounded
`sudo dockerd` start did not bring one up). Not installed, per the environment
contract. No production contact; no production credential was read.
**Verdict: NOT CERTIFIED** — the database-dependent half of the method is
**BLOCKED (no database in sandbox)**. No idempotency or RLS-surface claim is made.
**Claim status: `blocked`** (terminal — this run does not leave an `in_progress` claim).

## What was and was not verified

The method has seven steps. Steps 6 (scope match) and 7 (negative controls) are
fully exercised because they need no database. Steps 1–5 need a live PostgreSQL
instance and are BLOCKED. A blocked step is a verification gap, never a pass.

| Step | Result | Evidence class |
| --- | --- | --- |
| 1. Provision disposable PostgreSQL 15 | **BLOCKED** (no DB, no Docker daemon) | TEST-CONFIRMED |
| 2. Apply shim, then full chain (466) | **BLOCKED** (needs DB) | BLOCKED |
| 3. Idempotency replay | **BLOCKED** (needs DB) | BLOCKED |
| 4. Missing-object baseline rehearsal | **BLOCKED** (needs DB) | BLOCKED |
| 5. Prerequisites / privileges | **BLOCKED** (needs DB) | BLOCKED |
| 6. Scope match (`validate_convergence_plan.py`) | **PASS** (exit 0) | TEST-CONFIRMED |
| 7. Negative controls | **PASS** (all fail closed) | TEST-CONFIRMED |

## 6. Scope match — PASS

`python3 scripts/validate_convergence_plan.py` exits 0 and prints the ordered
reviewed set (13 migrations). The set matches
`supabase/contract/convergence_plan.approved.json` **exactly**, order included,
and all 13 per-migration SHA-256 values were recomputed from disk and matched
(13/13). This is a plan-vs-snapshot check only — it does **not** prove the chain
applies to a database, and it is not a substitute for steps 1–5.

## 7. Negative controls — PASS

A validator that passes everything is not a control. Two independent harnesses
plus five direct mutations were run:

- `bash scripts/test_convergence_guards.sh` → **21 passed / 0 failed** (exit 0).
  Disposable fixtures; no database, no network.
- `bash scripts/test_verifier_negatives.sh` → **8 passed / 0 failed** (exit 0).
  Simulates absent objects, a lying 404 body and network failure against a
  throwaway local HTTP server.
- Direct validator mutations (throwaway copies of the plan/snapshot; the real
  files were never mutated):

  | Control | Mutation | Exit | Expected |
  | --- | --- | --- | --- |
  | NC0 | none (baseline) | 0 | 0 |
  | NC1 | drop one entry from `reviewed_apply_set` | 5 | 5 |
  | NC2 | reorder `reviewed_apply_set` | 5 | 5 |
  | NC3 | mutate a SHA-256 in the approved snapshot | 8 | 8 |
  | NC4 | corrupt a migration file on disk | 8 | 8 |

  All fail closed. NC4 mutated a real migration and restored it; `git status
  --porcelain` was empty afterward, so no source change persisted.

## Blockers

- **BLK-DB (P0, BLOCKED)** — no PostgreSQL server/pg client and no Docker daemon
  in the sandbox. Steps 1–5 could not run and were not installed. Recorded as a
  verification gap, never a pass.
- **B1 (P0)** chain not idempotent — 92/466 replay failures. #636 / #640.
  *(carried forward; not re-verified this run)*
- **B2 (P0)** replay re-opens `public.user_xp` to `anon`. #645. *(carried
  forward; not re-verified)*
- **B3 (P0)** replay drops hardened tenant policies. #636 / #640. *(carried
  forward; not re-verified)*
- **B4 (P0, UNRESOLVED)** #614 — convergence-plan provenance not independently
  reproducible; `supabase/contract/verification_report.json` is gitignored and
  absent from the tree.
- **CI-wiring gap (SOURCE-CONFIRMED)** — the repository's only no-database
  fail-closed convergence proof does not run in blocking CI.
  `scripts/test_convergence_guards.sh` and `scripts/test_verifier_negatives.sh`
  are referenced by no workflow; `scripts/validate_convergence_plan.py` appears
  only in the `paths:` filters of `schema-drift.yml` (lines 35, 66), never in a
  `run:` step. Open PRs #643 and #656 propose the wiring but are unmerged at this
  SHA. This is the "review whether the relevant validator is wired into blocking
  CI" item from the do-not-stop-at-the-first-blocker rule.
- **CI runners** — GitHub Actions cannot allocate runners (`runner_id=0`, zero
  steps; run `42576836442`, job `129026344589`). No CI execution is claimed.

## Evidence

- `.artifacts/migration-rehearsal.json` — candidate SHA, exact commands, exit
  codes, tool versions and input hashes, so another agent can reproduce the run.
- This document.
- PR: (opened with this evidence; draft, human review only).

## Boundaries honoured

No migration, contract file or approved snapshot was edited. No disposable
database was created, so there was nothing to destroy. No production database or
Supabase project was contacted. `SUPABASE_DB_URL` and any service-role credential
were not read or used. A previous run's `GO` was not carried forward.

_This report was produced by an AI agent (OpenHands) on behalf of the repository
owner. AI output is never proof of success._
