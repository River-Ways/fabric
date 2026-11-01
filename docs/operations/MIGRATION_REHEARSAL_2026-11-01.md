# Migration-safety rehearsal - 2026-11-01 (Automation C)

Daily run of the Avenize database and migration-safety rehearsal for
`akinsify00511-cpu/fabric`. Disposable-database rehearsal only - **no
production contact of any kind.**

Candidate: `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0` (`main`).
Deliverable: `.artifacts/migration-rehearsal.json` (gitignored, so its full JSON
is reproduced verbatim in Appendix A).

**Verdict: NOT CERTIFIED - fail closed, for a concrete reason.** The chain
applies cleanly from empty, but it is **not idempotent**, and the **first replay
mutates the RLS surface**: it destroys eight security-relevant policies and
re-opens `public.user_xp` to `anon`/`public` reads.

| Rehearsal step | Result |
| --- | --- |
| 1. Provision disposable PostgreSQL 15 | **PASS** (postgres:15, scratch dbs) |
| 2. Apply shim + full chain | **PASS** - 466/466, baseline empty |
| 3. Idempotency replay | **FAIL** - 92/466, deterministic |
| 3a. RLS surface after replay | **FAIL** - 8 policies destroyed, 7 created, `user_xp` world-readable |
| 3b. Destructive re-apply (pass 2 -> 3) | **PASS** - object counts stable |
| 4. Missing-object baseline | **PASS** - silent no-op reproduced live |
| 5. Prerequisites / privileges | **PASS** - live |
| 6. Scope match | **PASS** (exit 0) |
| 7. Negative controls | **PASS** - NC1..NC4 + positive control |
| Static: convergence guards / verifier negatives / drift / approve | **PASS** |
| CI wiring | **PARTIAL** - apply-check blocking; guard harnesses not wired |

## Environment (probed before use)

| Item | Value |
| --- | --- |
| Database image | `postgres:15` (`postgres@sha256:40e8c839f86c404f9bd1c456bb83f11b205f2cd95d753b34c2d074e89ecee786`) |
| Server | PostgreSQL 15.19 (Debian 15.19-1.pgdg13+2) |
| Client | psql (PostgreSQL) 17.11 (Debian 17.11-0+deb13u1) |
| Databases | `scratch_db2` (apply+replay), `scratch_db3` (object diff), `scratch_db4` (privilege delta + exposure) - all disposable |
| Shim | `tests/database/ci_shim.sql`, sha256 `ad4b2e06...f1a7cec` |
| Chain | 466 `supabase/migrations/*.sql` |

The container was reached over `127.0.0.1:5433` with
`PGHOST/PGPORT/PGUSER/PGPASSWORD/PGDATABASE`; no production credential was read
or used. Docker required `sudo` in this sandbox.

## Step 2 - shim + full chain

`psql -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql` applied cleanly
(extensions `pgcrypto`, `ltree`; publication `supabase_realtime`; roles
`anon`/`authenticated`/`service_role`).

`python3 scripts/check_migration_apply.py` -> `Applied 466/466 migrations
cleanly. PASS: every migration applies cleanly.` (exit 0). Baseline
`scripts/migration_apply_baseline.json` is `{"known_failures": []}`, so this is a
genuine green, not a baselined allowance.

## Step 3 - idempotency replay (blocker B1)

Each migration was replayed with `psql -v ON_ERROR_STOP=1 -q -f <file>`:

```
REPLAY: total=466 failed=92 clean=374
    87  already exists
     3  cannot change return type
     1  is not unique (ambiguous overload)
```

Deterministic across two replays. This reproduces issue #636; no new issue is
filed for it. Representative verbatim errors:

```
20260818260000_profitability_decomposition.sql:460: ERROR: function name "profitability_leakage" is not unique
20260903150000_production_contract_reconciliation.sql:36: ERROR: cannot change return type of existing function
998_create_all_missing_tables.sql:588: ERROR: cannot change return type of existing function
zz_rpc_role_authorization_closure.sql:1520: ERROR: cannot change return type of existing function
zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:260: ERROR: tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts p_business_id without a membership guard
```

### 3a. The tenant RPC closure still does not hold on replay (blocker B2, known)

`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` fails at line 260
on replay - its own post-condition assertion. The offending RPC is
`public.intelligence_capacity(uuid)`. Verified live after replay:

```
intelligence_capacity | lang=sql | secdef=true | guard=false | auth_exec=true
```

A **unguarded `SECURITY DEFINER`** function over `staff`/`tasks`/`tickets`
remains callable by `authenticated`. Tracked as issue #636 / PR #638.

### 3b. The first replay mutates the RLS surface (blocker B3, NEW)

Object counts are **not** neutral across the *first* replay, only across later
ones. Policies and functions move in opposite directions:

| Object class | After clean apply (pass 1) | After first replay (pass 2) |
| --- | --- | --- |
| policies | 1093 | 1091 |
| functions | 775 | 776 |

A set diff of the `public` policies between pass 1 and pass 2:

**Destroyed by the replay (present after a clean apply, gone after replay):**

```
business_entitlements | Admins can manage business entitlements
business_entitlements | Business members can update entitlements
business_entitlements | Business members can view entitlements
business_entitlements | Staff can read own business entitlements
channel_members       | channel_members_select
requisitions          | Business members can insert requisitions
requisitions          | Business members can update requisitions
requisitions          | Business members can view requisitions
```

**Created by the replay:**

```
action_reversals      | action_reversals_business
channel_members       | Channel members visible
strategic_objectives  | objectives_managing
strategic_objectives  | objectives_viewable
user_xp               | Allow all on user_xp
user_xp               | XP own
```

**Mechanism.** On replay `074_critical_rls_fix.sql` aborts at line 34
(`policy "businesses_own_select" for table "businesses" already exists`), so it
never reaches line 118, which drops `Allow all on user_xp`. Then
`041_business_insert_policy.sql` re-runs from the top and re-creates the
world-open policy at line 97 (`CREATE POLICY "Allow all on user_xp" ON user_xp
FOR ALL USING (true) WITH CHECK (true)`) before itself aborting at line 145.
The net effect is a table that the clean chain had locked down, left open.

**Live exposure (BROWSER-equivalent probe on the disposable database).** After
replay, `public.user_xp` carries:

```
policyname = Allow all on user_xp | cmd=ALL | roles=public | using=true | check=true
```

The intended per-user controls (`user_xp_own_select` etc., `USING user_id =
auth.uid()`) are absent. Seeding one row for a victim user and reading as `anon`:

```
BEGIN; SET LOCAL ROLE anon; SELECT count(*), max(xp) FROM public.user_xp; ROLLBACK;
-> ANON_SEES_OTHER_USER_XP rows=1 xp=4242
```

So after a single replay an unauthenticated caller reads another user's XP row.
Writes remain mediated by the FK to `auth.users` (an `anon` insert of an
invented `user_id` is rejected), so the demonstrable exposure is read-side; the
world-open `FOR ALL` policy nonetheless grants write with no tenant predicate.

This is a different defect class from #636 (RPC closure) and #640 (unguarded
RPC last-definition), so it is reported as a new finding.

### 3c. Destructive re-application (pass 2 -> pass 3)

A further replay left object counts identical, so replay does not *continue* to
destroy objects; the mutation happens once, on the first replay.

| Object class | Count (pass 2 and pass 3) |
| --- | --- |
| tables | 549 |
| functions | 776 |
| policies | 1091 |
| triggers | 306 |

## Step 4 - missing-object baseline (live)

The documented hazard - an existing table re-declared with `CREATE TABLE IF NOT
EXISTS`, a silent no-op that never adds the missing columns - was reproduced
live. `ALTER TABLE ADD COLUMN IF NOT EXISTS` does land, so the repair shape is
correct. Static checker `scripts/check_shadowed_table_definitions.py` reports
`declared-more-than-once = 74` (75 including a fixture), `shadowed columns = 0`,
exit 0. `scripts/check_shadowed_repair_coverage.py`: baseline 330 = committed
330, generator output 259 (BEHIND the committed file - must not be regenerated
blindly), exit 0.

## Step 5 - prerequisites and privileges (live)

| Requirement | Present |
| --- | --- |
| extension `pgcrypto` | yes |
| extension `ltree` | yes |
| role `anon` | yes |
| role `authenticated` | yes |
| role `service_role` | yes |
| schema `auth` | yes |
| schema `storage` | yes |

## Step 6 - scope match

`python3 scripts/validate_convergence_plan.py --quiet` -> exit 0. The plan's
`reviewed_apply_set` (13 entries) matches `convergence_plan.approved.json`
**exactly**, order and per-migration SHA-256 included. `approve --check` ->
`approval matches the current plan` (exit 0). No drift.

## Step 7 - negative controls

The validator was exercised against a throwaway copy of `supabase/` and
`scripts/validate_convergence_plan.py`; **no repository file was modified**.

| Control | Mutation | Expected | Observed |
| --- | --- | --- | --- |
| NC1 | approved migration sha256 changed after review | 8 | **8** |
| NC2 | entry dropped from the reviewed set | 5 | **5** |
| NC3 | reviewed set reordered | 5 | **5** |
| NC4 | migration file body tampered (hash mismatch) | 8 | **8** |
| PC | unmodified plan (positive control) | 0 | **0** |

A validator that passes everything is not a control; this one fails closed on
every injected defect and passes the unmodified input.

## Static checks (no database)

| Check | Result |
| --- | --- |
| `bash scripts/test_convergence_guards.sh` | **PASS** - 21 passed / 0 failed |
| `bash scripts/test_verifier_negatives.sh` | **PASS** - 8 passed / 0 failed |
| `bash scripts/schema-drift-check.sh` | **PASS** - 0 unbacked tables, 0 unbacked RPCs |
| `python3 scripts/approve_convergence_plan.py --check` | **PASS** |

## CI wiring (blocker B4, NEW)

Blocking today:

- `.github/workflows/ci.yml` runs `python3 scripts/check_migration_apply.py` on
  push and pull_request to `main` (apply-from-empty is gated).
- `.github/workflows/schema-drift.yml` runs the drift check plus
  `check_shadowed_table_definitions.py` and `check_shadowed_repair_coverage.py`.
- `scripts/apply_convergence_plan.sh` invokes `validate_convergence_plan.py`.
- `tests/frontend/lib/convergenceGuards.test.ts` locks the fail-closed contract
  under `npm run test:unit`.

Not wired:

- `scripts/test_convergence_guards.sh` and `scripts/test_verifier_negatives.sh`
  are invoked by no workflow, even though both pass.
- **No CI job replays the migration chain**, so the non-idempotency in B1/B2/B3
  is unguarded: a regression that only appears on replay cannot be caught by the
  current pipeline.

Open PR #643 (`openhands/wire-convergence-guards-ci`) addresses the guard-harness
wiring. GitHub Actions runner allocation remains infrastructure BLOCKED
(`runner_id = 0`, zero steps); no workflow was observed to execute, and none is
claimed to have executed.

## Blockers

- **B1 (P0)** - the migration chain is not idempotent: 92/466 files fail on
  replay. Issue #636 (known).
- **B2 (P0, security)** - the tenant RPC authorization closure does not hold on
  replay; `intelligence_capacity` is left unguarded. Issue #636 / PR #638 (known).
- **B3 (P0, security, NEW)** - the first replay mutates the RLS surface: eight
  policies destroyed, `public.user_xp` left world-readable, `anon` can read
  another user's XP row. New finding; filed in this run.
- **B4 (P1, NEW)** - the convergence-guard and verifier-negative harnesses are
  not wired into CI and no job replays the chain. Partially addressed by PR #643.

## Safety

No production database was contacted. No migration or contract file was edited.
No production credential was read. The disposable container and all scratch
databases were destroyed at the end of the run. GitHub Actions runner allocation
is out of scope and remains infrastructure BLOCKED (`runner_id = 0`, zero steps)
- never reported as PASS.

## Appendix A - `.artifacts/migration-rehearsal.json` (verbatim)

The full JSON is committed at `.artifacts/migration-rehearsal.json` in this PR
and is reproduced verbatim below.

```json
{
  "automation": "C - database and migration safety rehearsal",
  "run_date_utc": "2026-11-01",
  "candidate_sha": "1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0",
  "repository": "akinsify00511-cpu/fabric",
  "authority": "disposable-database rehearsal only; no production contact",
  "database": {
    "image": "postgres:15",
    "image_digest": "postgres@sha256:40e8c839f86c404f9bd1c456bb83f11b205f2cd95d753b34c2d074e89ecee786",
    "server_version": "PostgreSQL 15.19 (Debian 15.19-1.pgdg13+2)",
    "client_version": "psql (PostgreSQL) 17.11 (Debian 17.11-0+deb13u1)",
    "databases": ["scratch_db2 (apply+replay)", "scratch_db3 (object diff)", "scratch_db4 (privilege delta + exposure)"],
    "destroyed_when_done": true
  },
  "inputs": {
    "shim": {
      "path": "tests/database/ci_shim.sql",
      "sha256": "ad4b2e06b1321247ee955d1d7c0bd91fd626c7fc5a0df2622bf5993f3f1a7cec"
    },
    "chain_length": 466,
    "apply_baseline": "scripts/migration_apply_baseline.json (known_failures = [])"
  },
  "steps": {
    "1_provision": {
      "status": "PASS",
      "evidence": "docker run postgres:15 (container b1bb92c7bf90); pg_isready accepting; select version() = 15.19"
    },
    "2_apply_shim_and_chain": {
      "status": "PASS",
      "exit_code": 0,
      "detail": "Applied 466/466 migrations cleanly",
      "command": "python3 scripts/check_migration_apply.py"
    },
    "3_idempotency_replay": {
      "status": "FAIL",
      "command": "python3 /tmp/replay.py (per-file: psql -v ON_ERROR_STOP=1 -q -f <migration>)",
      "total": 466,
      "clean": 374,
      "failed": 92,
      "deterministic": true,
      "failure_class_summary": {
        "already exists": 87,
        "cannot change return type": 3,
        "is not unique (ambiguous overload)": 1
      },
      "new_findings": {
        "first_replay_mutates_rls_surface": {
          "status": "FAIL",
          "severity": "P0",
          "detail": "The first replay is NOT object-count neutral for policies. Pass1 policies=1093, functions=775; pass2 policies=1091, functions=776. Eight policies present after a clean apply are destroyed by the replay and seven permissive/duplicate policies are created.",
          "policies_destroyed": [
            "business_entitlements|Admins can manage business entitlements",
            "business_entitlements|Business members can update entitlements",
            "business_entitlements|Business members can view entitlements",
            "business_entitlements|Staff can read own business entitlements",
            "channel_members|channel_members_select",
            "requisitions|Business members can insert requisitions",
            "requisitions|Business members can update requisitions",
            "requisitions|Business members can view requisitions"
          ],
          "policies_created": [
            "action_reversals|action_reversals_business",
            "channel_members|Channel members visible",
            "strategic_objectives|objectives_managing",
            "strategic_objectives|objectives_viewable",
            "user_xp|Allow all on user_xp",
            "user_xp|XP own",
            "user_xp|Users can view own XP (and 4 further duplicate per-user XP policies)"
          ]
        },
        "world_readable_user_xp_after_replay": {
          "status": "FAIL",
          "severity": "P0",
          "detail": "After the first replay, public.user_xp carries policy 'Allow all on user_xp' FOR ALL USING (true) WITH CHECK (true) on roles=public, while the intended per-user control (user_xp_own_select USING user_id = auth.uid()) is absent. The anon role has the INSERT/SELECT grant (GRANT ALL from migration 041) and can read any user's XP row.",
          "mechanism": "On replay, 074_critical_rls_fix.sql aborts at line 34 (policy businesses_own_select already exists), so it never reaches line 118 which drops 'Allow all on user_xp'. 041_business_insert_policy.sql then re-runs from the top and re-creates 'Allow all on user_xp' at line 97 before aborting at line 145.",
          "live_probe": "seed auth.users victim + user_xp row (xp=4242); BEGIN; SET LOCAL ROLE anon; SELECT count(*), max(xp) FROM public.user_xp; -> rows=1 xp=4242; ROLLBACK",
          "notes": "Writes are still mediated by the FK to auth.users (anon cannot invent a user_id), so the demonstrable exposure is read-side; the world-open FOR ALL policy also grants write without any tenant predicate."
        }
      }
    },
    "3b_destructive_reapply": {
      "status": "PASS",
      "detail": "object counts identical across passes 2 and 3",
      "counts": {
        "tables": 549,
        "functions": 776,
        "policies": 1091,
        "triggers": 306
      }
    },
    "4_missing_object_baseline": {
      "status": "PASS",
      "detail": "silent CREATE TABLE IF NOT EXISTS no-op reproduced live; ALTER TABLE ADD COLUMN IF NOT EXISTS lands; static checker reports 75 tables declared more than once (shadowed columns = 0)"
    },
    "5_prerequisites_privileges": {
      "status": "PASS",
      "detail": "extensions ltree+pgcrypto+plpgsql present; roles anon/authenticated/postgres/service_role present; auth schema present; storage schema present"
    },
    "6_scope_match": {
      "status": "PASS",
      "exit_code": 0,
      "command": "python3 scripts/validate_convergence_plan.py --quiet",
      "detail": "plan reviewed_apply_set (13) matches convergence_plan.approved.json exactly (order + per-migration sha256)"
    },
    "7_negative_controls": {
      "status": "PASS",
      "controls": {
        "NC1 mutated approved migration sha256 -> exit 8": 8,
        "NC2 dropped reviewed-set entry -> exit 5": 5,
        "NC3 reordered reviewed set -> exit 5": 5,
        "NC4 tampered migration body (hash mismatch) -> exit 8": 8,
        "PC positive control (unmodified plan) -> exit 0": 0
      },
      "method": "validator exercised against a throwaway copy of supabase/ + scripts/validate_convergence_plan.py; no repository file was modified"
    },
    "static_checks": {
      "convergence_guards": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "21 passed / 0 failed"
      },
      "verifier_negatives": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "8 passed / 0 failed"
      },
      "schema_drift_check": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "0 unbacked tables, 0 unbacked RPCs"
      },
      "approve_check": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "approval matches the current plan"
      },
      "shadowed_table_definitions": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "declared-more-than-once=74, shadowed columns=0"
      },
      "shadowed_repair_coverage": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "baseline 330 = committed 330; generator output 259 is BEHIND the committed file (do not regenerate blindly)"
      }
    },
    "ci_wiring": {
      "status": "PARTIAL",
      "blocking": [
        ".github/workflows/ci.yml runs python3 scripts/check_migration_apply.py on push/pull_request to main",
        ".github/workflows/schema-drift.yml runs schema drift + check_shadowed_table_definitions.py + check_shadowed_repair_coverage.py",
        "scripts/apply_convergence_plan.sh invokes validate_convergence_plan.py",
        "tests/frontend/lib/convergenceGuards.test.ts locks the fail-closed contract under npm run test:unit"
      ],
      "not_wired": [
        "scripts/test_convergence_guards.sh is not invoked by any workflow",
        "scripts/test_verifier_negatives.sh is not invoked by any workflow",
        "No CI job replays the migration chain (idempotency is unguarded)"
      ],
      "note": "PR #643 (openhands/wire-convergence-guards-ci) is open and addresses the guard-harness wiring. GitHub Actions runner allocation remains infrastructure BLOCKED (runner_id = 0, zero steps); no workflow was observed to execute."
    }
  },
  "verdict": "NOT CERTIFIED - fail closed",
  "blockers": [
    {
      "id": "B1",
      "severity": "P0",
      "title": "migration chain is not idempotent",
      "detail": "92/466 migrations fail on the first replay, deterministically. Issue #636.",
      "status": "KNOWN - not re-filed"
    },
    {
      "id": "B2",
      "severity": "P0",
      "title": "tenant RPC authorization closure does not hold on replay",
      "detail": "zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:260 fails its own assertion; public.intelligence_capacity(uuid) is left language=sql, SECURITY DEFINER, no membership guard, authenticated-executable. Verified live. Issue #636 / PR #638.",
      "status": "KNOWN - not re-filed"
    },
    {
      "id": "B3",
      "severity": "P0",
      "title": "first replay mutates the RLS surface and re-opens a world-readable table",
      "detail": "After a single replay, public.user_xp carries 'Allow all on user_xp' (FOR ALL USING true, roles=public) and loses the per-user SELECT/UPDATE policies; anon can read any user's XP row (live: rows=1 xp=4242). Eight security-relevant policies on business_entitlements, channel_members and requisitions are destroyed. Different class from #636 (RPC closure) and #640 (unguarded RPC last-definition).",
      "status": "NEW - reported in this run"
    },
    {
      "id": "B4",
      "severity": "P1",
      "title": "convergence guard and verifier-negative harnesses are not wired into CI",
      "detail": "scripts/test_convergence_guards.sh and scripts/test_verifier_negatives.sh pass locally but no workflow invokes them; no CI job replays the chain. Partially addressed by open PR #643.",
      "status": "NEW - reported in this run"
    }
  ],
  "safety": {
    "production_contact": "none",
    "production_credential_read": "none",
    "migrations_edited": "none",
    "contract_files_edited": "none",
    "disposable_databases_destroyed": true,
    "actions_runner": "infrastructure BLOCKED (runner_id = 0, zero steps) - never reported as PASS"
  }
}
```
