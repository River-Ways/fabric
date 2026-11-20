# Migration-safety rehearsal — 2026-11-20

**Automation:** C — Database and migration safety rehearsal
**Candidate:** `4c2f8565e3537491b9212b8e4d92f6a255358579` (`main`, depth-1 clone)
**Disposable DB:** `postgres:15` container `avenize-rehearsal` (host port 55432; PostgreSQL 15.20).
Scratch databases `rehearsal` (apply 1x then replay 2x), `reh_fresh` (1x control), `reh_missing`
(missing-object baseline). The pre-installed `dockerd` was started (no install, no package added);
a thin host `psql` shim forwarded into the container's own client so the repo scripts ran
unmodified. **No production contact.** `SUPABASE_DB_URL` was deliberately never read or used.
No migration and no approved plan was edited. The container was destroyed after the run.

**Verdict: NOT CERTIFIED** — the chain applies cleanly from empty, but it is **not idempotent**
(93/469 replay failures), a second apply **mutates the authorization surface**, and replay
**re-opens two security defects**: `anon` can write another user's XP, and
`intelligence_capacity(p_business_id)` loses its tenant guard. All four were observed on this
run's disposable database, not carried forward from a previous run.

**Claim status: `blocked`** (terminal — this run leaves no `in_progress` claim).
**Evidence:** `.artifacts/migration-rehearsal.json`.

## Results

| Step | Result | Class |
| --- | --- | --- |
| Provision disposable PostgreSQL 15 | PASS (15.20) | TEST-CONFIRMED |
| Shim apply (exit 0) | PASS | TEST-CONFIRMED |
| Fresh apply, repo script (469/469, exit 0) | PASS | TEST-CONFIRMED |
| Fresh apply, independent control (469/0) | PASS | TEST-CONFIRMED |
| Idempotency replay (376 ok / 93 fail) | **FAIL** | TEST-CONFIRMED |
| Grant surface, 1x vs 2x | **FAIL (mutated)** | TEST-CONFIRMED |
| Missing-object baseline (silent no-op) | **CONFIRMED LIVE** | TEST-CONFIRMED |
| Prerequisites / privileges (RLS on 544/544) | PASS | TEST-CONFIRMED |
| `anon` writes another user's XP after replay | **FAIL (security)** | SECURITY-CONFIRMED |
| `intelligence_capacity` loses tenant guard after replay | **FAIL (security)** | SECURITY-CONFIRMED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0, 13/13 sha256) | TEST-CONFIRMED |
| Negative controls (hash / drop / reorder) | PASS (8 / 5 / 5, fail closed) | TEST-CONFIRMED |
| Guards harness (`test_convergence_guards.sh`) | PASS (21 / 0) | TEST-CONFIRMED |
| Verifier negatives (`test_verifier_negatives.sh`) | PASS (8 / 0) | TEST-CONFIRMED |
| Offline shadowed-table check | PASS (0 shadowed columns) | TEST-CONFIRMED |
| Offline shadowed-repair coverage | PASS (330 = 330) | TEST-CONFIRMED |
| Convergence gates wired into blocking CI | **FAIL (not invoked)** | SOURCE-CONFIRMED |
| `tests/database/*.sql` suites | BLOCKED (not run by contract) | UNRESOLVED |
| GitHub Actions runner allocation | BLOCKED (`runner_id=0`, zero steps) | UNRESOLVED |

## Blockers (reported, not repaired)

1. **B1 (P0, TEST-CONFIRMED)** — chain **not idempotent**: 93/469 replay failures
   (74 `policy already exists`, 7 `relation already exists`, 4 `trigger already exists`,
   3 `type already exists`, 3 `cannot change return type`, 1 `function name not unique`,
   1 tenant-RPC self-assertion). Every failure is fail-closed; no silently destructive
   re-apply observed. #636 / #640.

2. **B2 (P0, TEST-CONFIRMED)** — a second apply **mutates the authorization surface** on the
   same database: `authenticated` table grants 1997 → 1943, `service_role` 1521 → 2229,
   policies 1093 → 1091, columns 7173 → 7176, functions 776 → 777. The effective privilege
   set depends on how many times the chain has run, so a rehearsed database is not evidence
   of what production holds. #636 / #640 / #645.

3. **B3 (P0, SECURITY-CONFIRMED)** — **`anon` can write another user's XP after replay.**
   `041_business_insert_policy.sql` grants `ALL` on `user_xp` to `anon` and creates
   `Allow all on user_xp` (`cmd=ALL`, `qual=true`). `074_critical_rls_fix.sql` drops that
   policy and replaces it with owner-scoped policies, but 074 aborts on replay at
   `policy "businesses_own_select" already exists` **before** reaching its `user_xp`
   section. The permissive policy reappears and the chain continues.
   Live probe at 2x: create an `auth.users` row, then `SET ROLE anon; INSERT INTO
   public.user_xp (user_id=<victim>, xp=99999, level=99)` → `INSERT 0 1`.
   At 1x the same insert is refused by RLS, so the exposure is created by the replay.
   Even at 1x, `anon` holds `DELETE,INSERT,REFERENCES,SELECT,TRIGGER,TRUNCATE,UPDATE` on
   `public.businesses` and `public.user_xp` from 041 — broader than least privilege and one
   policy edit away from exposure. Reconfirms #780 B4 and extends it.

4. **B4 (P0, SECURITY-CONFIRMED)** — **`intelligence_capacity(p_business_id)` loses its
   tenant guard after replay.** `zz_rpc_role_authorization_closure.sql` (position 425)
   defines it with a membership guard; on replay that file fails with `cannot change return
   type of existing function`, so the guarded body never lands.
   `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` (position 456) then
   correctly detects it and raises `tenant rpc closure failed`. The closure assertion is
   working — the defect is that the chain reaches a state where the assertion fails *after*
   earlier statements have already been applied. Reconfirms open issue #768.

5. **B5 (P1, SOURCE-CONFIRMED)** — the convergence fail-closed gates are **not wired into any
   workflow**. `scripts/test_convergence_guards.sh` is invoked by no workflow;
   `scripts/validate_convergence_plan.py` appears only inside `paths:` filters and is never
   executed; `scripts/test_verifier_negatives.sh` is invoked by no workflow. A validator that
   never runs cannot block a merge — the same "a gate that does not run is not a gate" pattern
   the repository already documented for `check_session_lifecycle.py`. #770 / #643 / #758.
   Not repaired here: wiring a new blocking job changes CI scope and consumes runner minutes,
   which is a release-scope change for human review.

6. **B6 (P2, TEST-CONFIRMED)** — `check_migration_apply.py` raises an uncaught
   `FileNotFoundError` and exits 1 when `psql` is absent, instead of reporting a clean BLOCKED.
   It still exits nonzero, so it is not a false green; the operator just sees a traceback.

## Why the fresh apply passes and the replay does not

The two conditions are independent, and only the second is certified here.

- From empty, the chain is **clean**: 469/469, twice, on two separate scratch databases.
- Replaying the same files on an already-migrated database is **not** a no-op. Most DDL in the
  legacy set is written for a first application only. Because `ON_ERROR_STOP` is set, each
  failing file aborts at its first error and **skips the rest of its own repairs** — which is
  how 074 and `zz_rpc_role_authorization_closure.sql` leave security work undone while later
  files keep running.

## What would change the verdict

- B1: replay becomes a no-op, or fails closed with zero non-idempotent statements.
- B2: surface counts identical at 1x and 2x.
- B3 / B4: replay leaves `anon` without write on `user_xp` and `intelligence_capacity` guarded.
- B5: the convergence guards execute in a blocking CI job.
- The `tests/database` suites executed against a disposable database and recorded.

## Discipline

No migration, contract, or approved plan was edited; the chain is the artifact under test, not
something to fix. Zero repair attempts were made against any blocker — all six are reported for
human authority. Elapsed at artifact write: 845 s of a 1800 s cap (soft stop 1200 s). The
disposable container and all three scratch databases were destroyed after the run.
