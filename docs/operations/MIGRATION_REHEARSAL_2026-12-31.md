# Migration-safety rehearsal — 2026-12-31

**Automation:** C — Database and migration safety rehearsal
**Candidate:** `ee853666ec98fde08273db0f83dad35f6829b227` (`main`, depth-1 clone)
**Disposable database:** PostgreSQL **15.20** in a `postgres:15` container, destroyed at the end of the run. No production contact; `SUPABASE_DB_URL` was never read; no migration and no contract file was edited (working tree clean for everything under `supabase/`).
**Verdict: NOT CERTIFIED.** The chain applies from scratch; the **replay** is the blocker, and it leaves a real cross-tenant hole behind.

| # | Step | Result | Class |
| --- | --- | --- | --- |
| 1 | Provision disposable PostgreSQL 15 | PASS (15.20, ready in 2s) | TEST-CONFIRMED |
| 2 | Shim + 469-migration chain via `check_migration_apply.py` | **PASS — 469/469, exit 0** | TEST-CONFIRMED |
| 3 | Idempotency replay | **FAIL — 376 pass / 93 fail** | TEST-CONFIRMED |
| 4 | Missing-object baseline | static SOURCE-CONFIRMED; live rehearsal not re-run this session | UNRESOLVED (live) |
| 5 | Prerequisites and privileges | PASS (live) | TEST-CONFIRMED |
| 6 | Scope match vs approved snapshot | PASS — 13/13, exact order + sha256 | TEST-CONFIRMED |
| 7 | Negative controls | PASS — guards 21/0, independent fixtures 10/10 | TEST-CONFIRMED |
| — | `tests/database/*.sql` suites | BLOCKED (out of scope per the run contract) | UNRESOLVED |

## 1. How the database was reached

The sandbox has no host `psql` and no `pg_isready`. `/usr/bin/dockerd` exists, so the daemon was started and the rehearsal ran inside a disposable `postgres:15` container with the repository bind-mounted read-only at its own path. A `/tmp/bin/psql` shim proxied host `psql` calls into the container, so `scripts/check_migration_apply.py` ran unmodified — no database package was installed on the host.

## 2. The chain applies cleanly (PASS)

```
tests/database/ci_shim.sql                      exit 0
python3 scripts/check_migration_apply.py        exit 0   Applied 469/469 migrations cleanly.
```

`.artifacts/logs/chain_apply.log`

## 3. Replay is not idempotent (P0, B1)

Second pass over the same database, one `psql -v ON_ERROR_STOP=1 -f <file>` per migration in filename order: **376 files pass, 93 fail.**

| Category | Count |
| --- | --- |
| `already exists` (policies, relations, triggers, types) | 88 |
| `cannot change return type of existing function` | 3 |
| `function name is not unique` (`20260818260000_profitability_decomposition.sql:460`) | 1 |
| `tenant rpc closure failed: …` (`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:260`) | 1 |

PostgreSQL 15 has no `CREATE POLICY IF NOT EXISTS`, so the 88 `already exists` failures are structural, not incidental.

**Data effect:** over **550** public tables, exactly two changed row count on replay, both upward and both from top-level `INSERT`s without `ON CONFLICT`: `commercial_prices` 7 → 14, `email_templates` 3 → 6. **No table lost rows.** Duplicated seeding, not data loss.

`.artifacts/logs/replay_failures.tsv`, `.artifacts/logs/replay_rowcounts.txt`

## 4. The security consequence — the offender is now identified (P0, B2)

The closure migration asserts that no `authenticated`-executable `SECURITY DEFINER` function may accept `p_business_id` without a membership predicate. After the replay, exactly one function violates it:

```
public.intelligence_capacity(p_business_id uuid)      -- SECURITY DEFINER, EXECUTE granted to authenticated
```

`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:260`

- The unguarded definition is `supabase/migrations/20260101000006_applied_intelligence.sql:122`, with `GRANT EXECUTE … TO authenticated` at `:255`. Its body filters `staff.business_id = p_business_id` and never checks that the caller belongs to that business.
- The guarded redefinition is `supabase/migrations/zz_rpc_role_authorization_closure.sql:1672`.

**Mechanism (INFERRED, from two source-confirmed facts):** on replay `zz_rpc_role_authorization_closure.sql` aborts at `:1520` — `get_subscription_invoices(uuid)`: *cannot change return type of existing function*. `ON_ERROR_STOP` ends the file there, so the guarded `intelligence_capacity` at `:1672` never runs and the early unguarded version survives. One replay failure therefore disables a later hardening step in the same file, and the final closure migration then refuses the resulting database.

**Impact:** any authenticated caller can pass another tenant's `business_id` and read that business's staff workload — `staff_id`, open task and ticket counts, and the over/under-utilised label. This is the concrete identity of the "replay-only security regression" earlier runs reported without a database.

`.artifacts/logs/tenant_closure_offender.txt`

## 5. Scope match is exact (PASS)

`python3 scripts/validate_convergence_plan.py` → exit 0, 13 reviewed migrations in order, every sha256 equal to the approved snapshot. The reviewed set was not widened after review. This proves provenance, not safety.

## 6. Negative controls (PASS)

`bash scripts/test_convergence_guards.sh` → **21 passed / 0 failed**, exit 0.

Independent fixtures on a disposable `REPO_ROOT` holding copies of the 13 reviewed migrations, positive controls bracketing the set:

| Control | Exit | Expected |
| --- | --- | --- |
| untouched fixture (positive, before) | 0 | 0 |
| reorder `reviewed_apply_set` | 5 | 5 |
| drop one entry | 5 | 5 |
| append unapproved entry | 5 | 5 |
| mutate an on-disk migration body | 8 | 8 |
| delete a named migration file | 7 | 7 |
| mutate an approved sha256 | 8 | 8 |
| unparseable plan | 2 | 2 |
| plan object with no reviewed set | 3 | 3 |
| restored fixture (positive, after) | 0 | 0 |

The real tree, the real plan and the approved snapshot were never mutated; only copies were.

## 7. The convergence gate still does not block a PR (B3, SOURCE-CONFIRMED)

`scripts/validate_convergence_plan.py` and `scripts/apply_convergence_plan.sh` appear in `.github/workflows/schema-drift.yml` **only** as `paths:` filters; `scripts/test_convergence_guards.sh` appears in no workflow. `scripts/check_migration_apply.py` is a `run:` step at `.github/workflows/ci.yml:244`, but that job needs a hosted runner, and Actions cannot allocate runners on this account (`runner_id=0`, zero steps = infrastructure BLOCKED). A drifted reviewed set would not block a PR today. Open fix: PR #808.

## 8. What this run did not do

- Did not edit any migration, the plan, or the approved snapshot — the chain is the artifact under test.
- Did not touch production or read a production credential.
- Did not run `tests/database/*.sql` (out of scope for this rehearsal).
- Did not re-run the live `CREATE TABLE IF NOT EXISTS` shadowed-column fixture; it stays static-confirmed here and live-confirmed by the 2026-12-23 run.

## Evidence boundary

**TEST-CONFIRMED:** chain apply 469/469, replay 376/93, offending function identity, row-count delta over 550 tables, extensions/roles, scope match, guard suite, 10 independent negative controls.
**SOURCE-CONFIRMED:** unguarded definition at `20260101000006:122`/`:255`, guarded redefinition at `zz_rpc_role_authorization_closure.sql:1672`, abort at `:1520`, CI wiring.
**BROWSER-CONFIRMED:** none. **SECURITY-CONFIRMED:** none — the cross-tenant reachability is established from the catalog state, not exploited.
**INFERRED:** the causal ordering that makes the replay failure disable the hardening step.
**UNRESOLVED:** whether the production database is in the same state; `tests/database/*.sql` behaviour.
