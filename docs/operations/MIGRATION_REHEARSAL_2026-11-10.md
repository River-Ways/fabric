# Migration-safety rehearsal — 2026-11-10 (Automation C)

**Candidate:** `f058729da6e6ea8b010dc10d445b887e123dc591` (`main`, depth-1 clone)
**Disposable DB:** **PROVISIONED** — a local `postgres:15` container
(`avz-rehearsal-db`, host port 55432, scratch db `rehearsal_scratch`,
PostgreSQL 15.19). The Docker CLI was present and a bounded `sudo dockerd`
started the daemon in this sandbox; `postgresql-client-17` was installed for
`psql`. This is the disposable instance the automation authorizes. No
production database or Supabase project was contacted; `SUPABASE_DB_URL` and any
service-role credential were not read or used.
**Verdict: NOT CERTIFIED** — the chain is **not idempotent** (92/466 replay
failures) and a second apply **mutates the RLS/grant surface**. Both are now
confirmed **live**, not carried forward.
**Claim status: `blocked`** (terminal — this run does not leave an `in_progress`
claim).

This is the first run in this series with a live database. Prior Automation C
runs (issues #673/#674/#680/#681) recorded the database half as BLOCKED. Every
result below is reproduced from fresh probe evidence on the candidate SHA — no
report was reconstructed from a plan.

## What was and was not verified

| Step | Result | Evidence class |
| --- | --- | --- |
| 1. Provision disposable PostgreSQL 15 | **PASS** (pg 15.19, connected) | TEST-CONFIRMED |
| 2. Apply shim, then full chain (466) | **PASS** (466/466 clean, exit 0) | TEST-CONFIRMED |
| 3. Idempotency replay | **FAIL** (374 ok / 92 fail) | TEST-CONFIRMED |
| 4. Missing-object baseline rehearsal | **CONFIRMED LIVE** (`inventory_categories`) | TEST-CONFIRMED |
| 5. Prerequisites / privileges | **PASS** | TEST-CONFIRMED |
| 6. Scope match (`validate_convergence_plan.py`) | **PASS** (exit 0) | TEST-CONFIRMED |
| 7. Negative controls | **PASS** (all fail closed) | TEST-CONFIRMED |
| `tests/database/*.sql` suites | **BLOCKED** (not run per environment contract) | BLOCKED |

## 2. Fresh apply — PASS

`tests/database/ci_shim.sql` applied first (exit 0). Then
`python3 scripts/check_migration_apply.py` on the fresh database:
**`Applied 466/466 migrations cleanly. PASS: every migration applies cleanly.`**
exit 0. The chain is syntactically and structurally sound on a clean shimmed
database.

## 3. Idempotency replay — FAIL

Replaying the whole chain a second time (the `schema-drift.yml` loop) gives
**466 total, 374 ok, 92 failed**. `check_migration_apply.py` cannot be used for
this pass because it refuses a non-fresh database by design, so the replay was
driven with the same `psql -v ON_ERROR_STOP=1 -f` loop the workflow uses.

Failure reasons:

| Reason | Count |
| --- | --- |
| `policy "..." already exists` | 73 |
| `relation "..." already exists` | 7 |
| `trigger "..." already exists` | 4 |
| `type "..." already exists` | 3 |
| `cannot change return type of existing function` | 3 |
| `function name "..." is not unique` | 1 |
| tenant RPC closure self-check failed | 1 |

The last entry is security-relevant: on replay,
`zzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql` fails with
`tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still
accepts p_business_id without a membership guard`. A replay therefore cannot be
trusted to preserve the tenant-RPC authorization closure.

## RLS / grant surface mutates on replay — FAIL

Measured on the same disposable database before and after the replay:

| Surface | Fresh | After replay | Delta |
| --- | --- | --- | --- |
| `public` policies | 1093 | 1091 | **-2** |
| `public` table grants | 7377 | 8027 | **+650** |
| `public` columns | 7169 | 7172 | +3 |
| `public` functions | 775 | 776 | +1 |

Grant changes: **704 grants gained, all `service_role`**; **54 grants lost, all
`authenticated`** — including `audit_logs`, `sso_audit_log`,
`webauthn_audit_log`, `webhook_logs`, `teams` and `commercial_prices`. A second
apply changes who can read and write.

Two honest caveats:

- The `-2` policy delta is confirmed; the **names** of the two lost policies
  were not captured because the fresh policy-key set was not snapshotted before
  the replay. This is a methodology gap to close next run (snapshot
  `pg_policies` keys immediately after the fresh apply).
- Blocker **B2** as previously stated ("replay re-opens `public.user_xp` to
  `anon`") was **not reproduced**: `user_xp` carries the same broad
  anon/authenticated DML grants on the fresh and the replayed database. The anon
  exposure is real but it is a **standing** grant-surface finding, not a
  replay-induced change.

## 4. Missing-object baseline — CONFIRMED LIVE

The documented hazard (an existing table declared with `CREATE TABLE IF NOT
EXISTS` is a silent no-op and never adds missing columns) reproduces live:

- After the **fresh** apply, `public.inventory_categories` has
  `{business_id, created_at, id, name, parent_id, updated_at}`.
- After the **replay**, it has those **plus** `color`, `description`, `icon`.

Root cause: `998_create_all_missing_tables.sql` creates `inventory_categories`
but sorts **after** `20261008200500_shadowed_column_repair.sql`. On a fresh chain
the repair's `DO` block sees `to_regclass('public.inventory_categories') IS NULL`
and returns early; the table is then created without the three columns. They
land only on a second pass. A fresh production apply and a replayed apply
therefore produce **different schemas**.

## 5. Prerequisites / privileges — PASS

Present before dependent objects are created: extensions `pgcrypto`, `ltree`,
`plpgsql`; roles `anon`, `authenticated`, `service_role`; schemas `auth`,
`storage`, `supabase_migrations` (supplied by the shim).

## 6. Scope match — PASS

`python3 scripts/validate_convergence_plan.py` exits 0 and prints the ordered
reviewed set (13 migrations). The set matches
`supabase/contract/convergence_plan.approved.json` **exactly**, order included,
and all 13 per-migration SHA-256 values were recomputed from disk and matched
(13/13). This is a plan-vs-snapshot check only — it does **not** prove the chain
applies to a database, and it is not a substitute for steps 1–5.

## 7. Negative controls — PASS

A validator that passes everything is not a control.

- `bash scripts/test_convergence_guards.sh` → **21 passed / 0 failed** (exit 0).
- `bash scripts/test_verifier_negatives.sh` → **8 passed / 0 failed** (exit 0).
- Direct validator mutations (throwaway copies; the real files were never
  mutated):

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

- **B1 (P0, TEST-CONFIRMED)** — chain not idempotent: 92/466 replay failures.
  #636 / #640. *Confirmed live this run.*
- **B3 (P0, TEST-CONFIRMED)** — replay mutates the RLS/grant surface (policies
  -2; 54 `authenticated` grants dropped; 704 `service_role` grants added).
  #636 / #640. *Confirmed live this run.*
- **B5 (P1, TEST-CONFIRMED)** — order-sensitive missing-object divergence:
  a fresh apply creates `inventory_categories` without `color/description/icon`.
  *Confirmed live this run.*
- **B2 (P0)** — user_xp anon grants: present in **both** fresh and replayed
  states, so not a replay-induced change. #645. *Refined this run.*
- **B4 (P0, UNRESOLVED)** — #614 — convergence-plan provenance not independently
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
  steps; run `42686463761`, job `129394507090`). No CI execution is claimed.
- **`tests/database/*.sql` suites** — BLOCKED (not run in this sandbox, per the
  environment contract). A verification gap, never a pass.

## Evidence

- `.artifacts/migration-rehearsal.json` — candidate SHA, exact commands, exit
  codes, tool versions and input hashes, so another agent can reproduce the run.
- This document.
- PR: (opened with this evidence; draft, human review only).

## Boundaries honoured

No migration, contract file or approved snapshot was edited. The disposable
database was created and then **destroyed**. No production database or Supabase
project was contacted. `SUPABASE_DB_URL` and any service-role credential were
not read or used. A previous run's `GO` was not carried forward.

_This report was produced by an AI agent (OpenHands) on behalf of the repository
owner. AI output is never proof of success._
