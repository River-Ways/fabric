# Migration-safety rehearsal — 2026-11-19

**Automation:** C — Database and migration safety rehearsal
**Candidate:** `36f0c4a9c70c779da32d0b8562c86971a23501c7` (`main`, depth-1 clone)
**Disposable DB:** local `postgres:15` container `avenize-rehearsal` (host port 55432;
PostgreSQL 15.20; scratch DBs `rehearsal`, `reh_missing`; repo mounted read-only at
`/repo`). The pre-installed `dockerd` was started (no install) and `postgres:15` was
pulled; a thin host `psql` shim forwarded to the container's client so
`scripts/check_migration_apply.py` ran unmodified. **No production contact.**
`SUPABASE_DB_URL` was deliberately never read or used. No migration and no approved plan
was edited. The container was destroyed after the run.

**Verdict: NOT CERTIFIED.** The chain applies cleanly from scratch (468/468), but it is
not idempotent (92/468 fail on replay), a second apply mutates the privilege surface, the
silent `CREATE TABLE IF NOT EXISTS` no-op was confirmed live, and a partial replay leaves
weaker RLS than a clean apply.

**Claim status:** `blocked` (terminal — no `in_progress` claim is left behind).
**Evidence:** PR #779 (draft) · `.artifacts/migration-rehearsal.json`.

## Correction made during this run

A first pass reported "anon can write `user_xp`" as a standalone security defect. That was
wrong: it was measured on the **replayed** database. A second database, applied once from
scratch, has no permissive policy and denies the same insert with
`new row violates row-level security policy`. The cause: `041` creates
`Allow all on user_xp` (`USING true`) and `074_critical_rls_fix.sql` drops it, but during a
replay `074` aborts at line 34 and never reaches its `user_xp` section. The finding is
kept, re-attributed to B1 and narrowed to "after a partial replay". This is the
clean-apply-vs-replay confounder the second database exists to catch.

## Results

| Step | Result | Class |
| --- | --- | --- |
| Provision disposable PostgreSQL 15 | PASS (15.20) | TEST-CONFIRMED |
| Shim apply (exit 0) | PASS | TEST-CONFIRMED |
| Fresh apply (468/468 clean, exit 0) | PASS | TEST-CONFIRMED |
| Idempotency replay (376 ok / 92 fail) | **FAIL** | TEST-CONFIRMED |
| Grant surface before vs after replay | **FAIL (mutated)** | TEST-CONFIRMED |
| Missing-object baseline (silent no-op) | **CONFIRMED LIVE** | TEST-CONFIRMED |
| Prerequisites / privileges (RLS on 544/544) | PASS | TEST-CONFIRMED |
| Clean-apply cross-check on a second database | PASS (baseline reproduced) | TEST-CONFIRMED |
| `anon` write to `public.user_xp`: clean apply | **DENIED by RLS** (correct) | TEST-CONFIRMED |
| `anon` write to `public.user_xp`: after replay | **ALLOWED** (weak RLS) | TEST-CONFIRMED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0, 13/13 sha256) | TEST-CONFIRMED |
| Negative controls (hash / drop / reorder / add / missing / dup / garbage) | PASS (8/8 fail closed) | TEST-CONFIRMED |
| Guards harness (`test_convergence_guards.sh`) | PASS (21 / 0) | TEST-CONFIRMED |
| Verifier negatives (`test_verifier_negatives.sh`) | PASS (8 / 0) | TEST-CONFIRMED |
| Offline shadowed-table check | PASS (0 shadowed columns) | TEST-CONFIRMED |
| Offline schema-drift check | PASS (0 unbacked) | TEST-CONFIRMED |
| `tests/database/*.sql` suites | BLOCKED (not run by contract) | UNRESOLVED |
| GitHub Actions runner allocation | BLOCKED (`runner_id=0`, zero steps) | TEST-CONFIRMED |

## Blockers (reported, not repaired)

1. **B1 (P0, TEST-CONFIRMED)** — chain **not idempotent**: 92/468 replay failures
   (87 already-exists, 3 cannot-change-return-type, 1 function-name-not-unique,
   1 tenant-RPC closure self-assertion). Every failure is fail-closed; no silently
   destructive re-apply observed. #636 / #640.
2. **B2 (P0, TEST-CONFIRMED)** — a second apply **mutates the privilege surface** on the
   same database: `authenticated` table grants 1997 → 1943, `service_role` 1521 → 2229,
   `authenticated` routine grants 709 → 595, `service_role` 420 → 752, `PUBLIC` 446 → 444,
   policies 1093 → 1091. The effective authorization surface depends on how many times
   the chain has run. #636 / #640 / #645.
3. **B3 (P0, TEST-CONFIRMED)** — silent `CREATE TABLE IF NOT EXISTS` no-op: reproduced live
   on `public.comment_attachments` (`new_col` absent, 2 columns). Surfaces later as
   `SQLSTATE 42703`. The committed tree currently reports 0 shadowed columns, so this is a
   live confirmation of the failure mode, not of a present defect in the tree. #645.
4. **B4 (P0, TEST-CONFIRMED)** — a **partial replay leaves weaker RLS than a clean apply**.
   `041` creates `Allow all on user_xp` (`FOR ALL USING true`) and grants `ALL` to `anon`;
   `074_critical_rls_fix.sql` drops that policy, but during a replay `074` aborts at line 34
   (`policy "businesses_own_select" already exists`) and never reaches its `user_xp`
   section. On the replayed database `SET LOCAL ROLE anon; INSERT INTO public.user_xp ...`
   succeeded (`INSERT 0 1`), then rolled back. On a clean apply the same insert is denied:
   `new row violates row-level security policy for table "user_xp"`.
   This is a consequence of B1, not an independent clean-apply defect. The `anon` GRANTs on
   `user_xp` and `businesses` exist on a clean apply too but are gated by RLS; tightening
   them is a security-control change left to human review.
5. **B5 (P0, UNRESOLVED)** — convergence-plan provenance not independently reproducible
   (`supabase/contract/verification_report.json` is gitignored and absent). The approved
   snapshot is its own trust anchor: narrowing the plan and the snapshot together passes
   the validator. #614.
6. **B6 (P1, SOURCE-CONFIRMED)** — the fail-closed convergence harness
   (`test_convergence_guards.sh`) and the verifier negatives have **no `run:` step** in any
   workflow; `validate_convergence_plan.py` appears only in `paths:` filters. The controls
   that prove the gate fails closed never execute in CI. The shadowed-table and
   schema-drift checks are wired (`schema-drift.yml:142`, `:147`). #643 / #656.
7. **B7 (P1, TEST-CONFIRMED)** — GitHub Actions cannot allocate runners. Infrastructure
   BLOCKED, never PASS. No billing change attempted.

## What was not carried forward

The previous run's verdict was not reused. Chain length moved 467 → 468 (one migration
added since `54d587b`), and every result above was re-observed on this candidate's own
disposable databases. The replay-failure count is unchanged at 92.

## Method note — two databases, on purpose

Two independent databases were used: `rehearsal` (applied once, then replayed) and
`reh_clean` (applied once, never replayed). The clean database reproduced the pre-replay
grant baseline exactly and is what caught the wrong B4 first draft. Any finding that
depends on replay state is labelled as such.

## Reproduction

See `reproduction.steps` in `.artifacts/migration-rehearsal.json`. The `psql` shim only
forwarded to the container and rewrote `/workspace/fabric/*` to `/repo/*`; no script was
modified to make a check pass. Both disposable containers were destroyed after the run.
