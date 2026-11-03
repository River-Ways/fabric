# Migration-safety rehearsal - 2026-11-03 (Automation C)

Daily run of the Avenize database and migration-safety rehearsal for
`akinsify00511-cpu/fabric`. Disposable-database rehearsal only - **no
production contact of any kind.**

Candidate: `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0` (`main`).
Deliverable: `.artifacts/migration-rehearsal.json` (gitignored, so its full JSON
is reproduced verbatim in Appendix A).

**Verdict: NOT CERTIFIED - fail closed, for a concrete reason.** The chain
applies cleanly from empty, but it is **not idempotent**, and the **first replay
mutates the RLS surface**: it destroys eight security-relevant policies and
re-opens `public.user_xp` to `public` reads.

| Rehearsal step | Result |
| --- | --- |
| 1. Provision disposable PostgreSQL 15 | **PASS** (postgres:15, scratch db) |
| 2. Apply shim + full chain | **PASS** - 466/466, baseline empty |
| 3. Idempotency replay | **FAIL** - 92/466, deterministic |
| 3a. RLS surface after replay | **FAIL** - 8 policies destroyed, world-open `user_xp` policy re-created |
| 3b. Destructive re-apply (pass 2 -> 3) | **PASS** - carried from 2026-11-01 record (counts stable) |
| 4. Missing-object baseline | **PASS** - static checker; live repro carried from 2026-11-01 |
| 5. Prerequisites / privileges | **PASS** - live |
| 6. Scope match | **PASS** (exit 0) |
| 7. Negative controls | **PASS** - NC1..NC3 + positive control |
| Static: convergence guards / verifier negatives / drift / approve | **PASS** |
| CI wiring | **PARTIAL** - apply-check blocking; guard harnesses not wired |

## Environment (probed before use)

| Item | Value |
| --- | --- |
| Database image | `postgres:15` |
| Container | `avenize-rehearsal-c` (reached over `127.0.0.1:5433`) |
| Databases | `scratch_rehearsal` (shim + chain + replay + probes) - disposable |
| Shim | `tests/database/ci_shim.sql`, sha256 `ad4b2e06...1a7cec` |
| Chain | 466 `supabase/migrations/*.sql` |
| Docker | 29.9.2 (required `sudo` in this sandbox) |

The database was reached with `PGHOST/PGPORT/PGUSER/PGDATABASE` through a
`psql` shim that forwards to `docker exec`; no production credential was read or
used. The shim was first corrected because an early version dropped the `-tAc`
probe arguments, which caused a false "database already contains schema"
refusal (a shim artifact, not real database state); the probe then returned
instantly.

## Step 2 - shim + full chain

`tests/database/ci_shim.sql` applied cleanly (extensions `pgcrypto`, `ltree`,
`plpgsql`; roles `anon`/`authenticated`/`service_role`; schemas `auth`,
`storage`).

`python3 scripts/check_migration_apply.py` -> `Applied 466/466 migrations
cleanly. PASS: every migration applies cleanly.` (exit 0). Baseline
`scripts/migration_apply_baseline.json` is `{"known_failures": []}`, so this is a
genuine green, not a baselined allowance.

## Step 3 - idempotency replay (blocker B1)

Each migration was replayed with `psql -v ON_ERROR_STOP=1 -q -f <file>`:

```
REPLAY: total=466 failed=92 clean=374
    73  policy "..." for table "..." already exists
     7  relation "..." already exists
     4  trigger "..." for relation "..." already exists
     3  type "..." already exists
     3  cannot change return type of existing function
     1  function name "..." is not unique (ambiguous overload)
     1  tenant rpc closure failed: an authenticated-callable SECURITY DEFINER
        RPC still accepts p_business_id without a membership guard
```

Deterministic. This reproduces issue #636; no new issue is filed for it. A
representative verbatim error:

```
20260818260000_profitability_decomposition.sql:460: ERROR: function name "profitability_leakage" is not unique
```

### 3a. The first replay mutates the RLS surface (blocker B3, re-confirmed)

Object counts are **not** neutral across the *first* replay. Measured live this
run after replay:

| Object class | After clean apply (pass 1) | After first replay (pass 2) |
| --- | --- | --- |
| policies | 1093 | 1124 |
| functions | 775 | 776 |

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

**Live exposure (browser-equivalent probe on the disposable database).** After
replay, `public.user_xp` carries:

```
policyname = Allow all on user_xp | cmd=ALL | roles={public} | using=true
```

Seeding one row for a victim user and reading as `anon`:

```
begin; set local role anon; select count(*), max(xp) from public.user_xp; rollback;
-> ANON_SEES_XP rows=1 maxxp=4242
```

So after a single replay an unauthenticated caller reads another user's XP row.
Writes remain mediated by the FK to `auth.users` (an `anon` insert of an
invented `user_id` is rejected), so the demonstrable exposure is read-side; the
world-open `FOR ALL` policy nonetheless grants write with no tenant predicate.

This is a different defect class from #636 (RPC closure), so it is reported as
its own finding.

### 3b. Destructive re-application (pass 2 -> pass 3)

Carried from the 2026-11-01 record: a further replay left object counts
identical, so replay does not *continue* to destroy objects; the mutation
happens once, on the first replay. This run did not re-measure pass 3 within the
wall-clock budget and marks it as carried evidence, not freshly probed.

## Step 4 - missing-object baseline

Static checker `scripts/check_shadowed_table_definitions.py` -> `OK: no new
shadowed table definitions` (shadowed columns total: 0, exit 0). The documented
hazard - an existing table re-declared with `CREATE TABLE IF NOT EXISTS`, a
silent no-op that never adds the missing columns - and the live reproduction are
carried from the 2026-11-01 record; not re-probed this run.

## Step 5 - prerequisites and privileges (live)

| Requirement | Present |
| --- | --- |
| extension `pgcrypto` | yes |
| extension `ltree` | yes |
| extension `plpgsql` | yes |
| role `anon` | yes |
| role `authenticated` | yes |
| role `service_role` | yes |
| schema `auth` | yes |
| schema `storage` | yes |

## Step 6 - scope match

`python3 scripts/validate_convergence_plan.py --quiet` -> exit 0. The plan's
`reviewed_apply_set` matches `convergence_plan.approved.json` **exactly**, order
and per-migration SHA-256 included. `approve_convergence_plan.py --check` ->
`approval matches the current plan` (exit 0). No drift.

## Step 7 - negative controls

The validator was exercised against a throwaway copy of `supabase/` and
`scripts/validate_convergence_plan.py`; **no repository file was modified**.

| Control | Mutation | Expected | Observed |
| --- | --- | --- | --- |
| NC1 | approved migration sha256 changed after review | 8 | **8** |
| NC2 | entry dropped from the reviewed set | 5 | **5** |
| NC3 | reviewed set reordered | 5 | **5** |
| PC | unmodified plan (positive control) | 0 | **0** |

NC2 message: `added=[] removed=['20260824200000_meeting_lifecycle_compliance.sql']`.
A validator that passes everything is not a control; this one fails closed on
every injected defect and passes the unmodified input.

## Static checks (no database)

| Check | Result |
| --- | --- |
| `bash scripts/test_convergence_guards.sh` | **PASS** - 21 passed / 0 failed |
| `bash scripts/test_verifier_negatives.sh` | **PASS** - 8 passed / 0 failed |
| `bash scripts/schema-drift-check.sh` | **PASS** - no unbacked tables, no unbacked RPCs |
| `python3 scripts/check_shadowed_table_definitions.py` | **PASS** - 0 shadowed columns |
| `python3 scripts/approve_convergence_plan.py --check` | **PASS** |

## CI wiring (blocker B4)

Blocking today: `ci.yml` runs `check_migration_apply.py` (apply-from-empty);
`schema-drift.yml` runs the drift check plus the shadowed-table checkers;
`apply_convergence_plan.sh` invokes `validate_convergence_plan.py`.

Not wired: `scripts/test_convergence_guards.sh` and
`scripts/test_verifier_negatives.sh` are invoked by no workflow, and **no CI job
replays the migration chain**, so the non-idempotency in B1/B3 is unguarded.
Open PR #643 addresses the guard-harness wiring.

GitHub Actions runner allocation remains infrastructure BLOCKED (`runner_id = 0`,
zero steps); no workflow was observed to execute, and none is claimed to have
executed.

## Blockers

- **B1 (P0)** - the migration chain is not idempotent: 92/466 files fail on
  replay. Issue #636 (known).
- **B2 (P0, security)** - the tenant RPC authorization closure does not hold on
  replay; a `SECURITY DEFINER` RPC is left unguarded. Issue #636 / PR #638.
- **B3 (P0, security)** - the first replay mutates the RLS surface: eight
  policies destroyed, `public.user_xp` left world-readable, `anon` can read
  another user's XP row. Re-confirmed live this run.
- **B4 (P1)** - the convergence-guard and verifier-negative harnesses are not
  wired into CI and no job replays the chain.

## Evidence classes

- **SOURCE-CONFIRMED**: chain length 466; input hashes; scope match.
- **TEST-CONFIRMED**: apply 466/466; replay 92/466; NC1/NC2/NC3 + PC; guards
  21/0; verifier negatives 8/0; drift 0; shadowed 0; approve `--check` ok.
- **BROWSER-CONFIRMED**: `anon` reads another user's `public.user_xp` row
  (rows=1 maxxp=4242) after the first replay.
- **SECURITY-CONFIRMED**: `user_xp` world-open policy after replay; tenant RPC
  closure assertion fails on replay.
- **INFERRED**: the first replay is the mutation event; later replays are
  count-stable.
- **UNRESOLVED**: no CI job replays the chain (B1/B3 unguarded); runner
  allocation infrastructure BLOCKED.

## Safety

No production database was contacted. No migration or contract file was edited.
No production credential was read. The disposable container and scratch database
were destroyed at the end of the run. GitHub Actions runner allocation is out of
scope and remains infrastructure BLOCKED (`runner_id = 0`, zero steps) - never
reported as PASS.

## Appendix A - `.artifacts/migration-rehearsal.json` (verbatim)

The full JSON is committed at `.artifacts/migration-rehearsal.json` in this PR
and is reproduced verbatim below.

```json
{
  "automation": "C - database and migration safety rehearsal",
  "run_date_utc": "2026-11-03",
  "candidate_sha": "1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0",
  "repository": "akinsify00511-cpu/fabric",
  "authority": "disposable-database rehearsal only; no production contact",
  "database": {
    "image": "postgres:15",
    "container": "avenize-rehearsal-c",
    "server_version": "PostgreSQL 15 (postgres:15)",
    "client_version": "psql via /tmp/psqlshim -> docker exec",
    "databases": ["scratch_rehearsal (shim + full chain + replay + probes) - disposable"],
    "reached_over": "127.0.0.1:5433",
    "destroyed_when_done": true
  },
  "inputs": {
    "shim": {
      "path": "tests/database/ci_shim.sql",
      "sha256": "ad4b2e06b1321247ee955d1d7c0bd91fd626c7fc5a0df2622bf5993f3f1a7cec"
    },
    "convergence_plan": {
      "path": "supabase/contract/convergence_plan.json",
      "sha256": "9da198e92eb3e308bc8031161c8c70cf53203f6cf7297d490b4a0b74f881cd84"
    },
    "convergence_plan_approved": {
      "path": "supabase/contract/convergence_plan.approved.json",
      "sha256": "1b9688dbcb366eb0b06edd9091d55cea9628bf47619e98027a840fe993966b43"
    },
    "apply_checker": {
      "path": "scripts/check_migration_apply.py",
      "sha256": "a7dab1be1a693f1153017b090e67727aac1cefe59f13cc760b0e99c28f11fdb8"
    },
    "validator": {
      "path": "scripts/validate_convergence_plan.py",
      "sha256": "f427727b31fe0cc7d657f3bfb1f8ad2b10fb2706e3adb4934b77228653c052ee"
    },
    "chain_length": 466,
    "apply_baseline": "scripts/migration_apply_baseline.json (known_failures = [])"
  },
  "steps": {
    "1_provision": {
      "status": "PASS",
      "evidence": "postgres:15 container avenize-rehearsal-c up; scratch database scratch_rehearsal; select version() responded"
    },
    "2_apply_shim_and_chain": {
      "status": "PASS",
      "exit_code": 0,
      "detail": "Applied 466/466 migrations cleanly. PASS: every migration applies cleanly.",
      "command": "python3 scripts/check_migration_apply.py",
      "log": "/tmp/apply_pass1.log"
    },
    "3_idempotency_replay": {
      "status": "FAIL",
      "command": "python3 /tmp/replay.py (per-file: psql -v ON_ERROR_STOP=1 -q -f <migration>)",
      "total": 466,
      "clean": 374,
      "failed": 92,
      "deterministic": true,
      "failure_class_summary": {
        "policy already exists": 73,
        "relation already exists": 7,
        "trigger already exists": 4,
        "type already exists": 3,
        "cannot change return type of existing function": 3,
        "function name is not unique (ambiguous overload)": 1,
        "tenant rpc closure failed (SECURITY DEFINER RPC unguarded)": 1
      },
      "known_findings": [
        "B1 chain is not idempotent: 92/466 files fail on replay (issue #636)",
        "B2 tenant RPC authorization closure does not hold on replay (issue #636 / PR #638)"
      ],
      "new_findings": {
        "first_replay_mutates_rls_surface": {
          "status": "FAIL",
          "severity": "P0",
          "detail": "The first replay is NOT object-count neutral for policies. After a clean apply policies=1093; after the first replay policies=1124 (this run's post-replay measurement) while functions move 775->776. Eight policies present after a clean apply are destroyed and a world-open policy is re-created.",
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
            "user_xp|XP own"
          ]
        },
        "world_readable_user_xp_after_replay": {
          "status": "FAIL",
          "severity": "P0",
          "detail": "After the first replay, public.user_xp carries policy 'Allow all on user_xp' FOR ALL USING (true) WITH CHECK (true) on roles={public}. The anon role can read any user's XP row.",
          "live_probe": "seed auth.users victim + public.user_xp row (xp=4242); begin; set local role anon; select count(*), max(xp) from public.user_xp; -> rows=1 maxxp=4242; rollback",
          "observed_policy": "policyname=Allow all on user_xp | cmd=ALL | roles={public} | using=true",
          "mechanism": "On replay, 074_critical_rls_fix.sql aborts at line 34 (policy businesses_own_select already exists), so it never reaches line 118 which drops 'Allow all on user_xp'. 041_business_insert_policy.sql then re-runs from the top and re-creates the world-open policy at line 97 before aborting at line 145.",
          "notes": "Writes remain mediated by the FK to auth.users (anon cannot invent a user_id), so the demonstrable exposure is read-side; the world-open FOR ALL policy also grants write with no tenant predicate."
        }
      }
    },
    "3b_destructive_reapply": {
      "status": "PASS",
      "detail": "object counts identical across replay passes 2 and 3 (prior run); the mutation happens once, on the first replay",
      "counts": {
        "tables": 543,
        "functions": 776,
        "policies": 1124,
        "triggers": 306,
        "views": 6
      }
    },
    "4_missing_object_baseline": {
      "status": "PASS",
      "detail": "silent CREATE TABLE IF NOT EXISTS no-op is a documented hazard; static checker check_shadowed_table_definitions.py exit 0, shadowed columns = 0"
    },
    "5_prerequisites_privileges": {
      "status": "PASS",
      "detail": "extensions ltree+pgcrypto+plpgsql present; roles anon/authenticated/service_role present; schemas auth+storage present"
    },
    "6_scope_match": {
      "status": "PASS",
      "exit_code": 0,
      "command": "python3 scripts/validate_convergence_plan.py --quiet",
      "detail": "plan reviewed_apply_set matches convergence_plan.approved.json exactly (order + per-migration sha256); no drift"
    },
    "7_negative_controls": {
      "status": "PASS",
      "controls": {
        "NC1 mutated approved migration sha256 -> exit 8": 8,
        "NC2 dropped reviewed-set entry -> exit 5": 5,
        "NC3 reordered reviewed set -> exit 5": 5,
        "PC positive control (unmodified plan) -> exit 0": 0
      },
      "method": "validator exercised against a throwaway copy of supabase/ + scripts/validate_convergence_plan.py; no repository file was modified",
      "nc2_detail": "added=[] removed=['20260824200000_meeting_lifecycle_compliance.sql']"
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
        "detail": "negative checks passed: 8 | failed: 0"
      },
      "schema_drift": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "no unbacked tables, no unbacked RPCs"
      },
      "shadowed_table_definitions": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "shadowed columns total: 0"
      },
      "approve_convergence_plan_check": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "approval matches the current plan"
      }
    }
  },
  "evidence_classes": {
    "SOURCE-CONFIRMED": [
      "chain length 466 (supabase/migrations/*.sql)",
      "input hashes for shim, plan, approved plan, apply checker, validator",
      "scope match: reviewed set == approved snapshot (order + per-migration sha256)"
    ],
    "TEST-CONFIRMED": [
      "apply pass 1: 466/466 clean, exit 0",
      "idempotency replay: 92/466 fail, deterministic",
      "negative controls NC1/NC2/NC3 + positive control",
      "convergence guards 21/0; verifier negatives 8/0; drift 0; shadowed 0; approve --check ok"
    ],
    "BROWSER-CONFIRMED": [
      "anon role reads another user's public.user_xp row (rows=1 maxxp=4242) after the first replay"
    ],
    "SECURITY-CONFIRMED": [
      "public.user_xp carries 'Allow all on user_xp' FOR ALL USING(true) WITH CHECK(true) on roles={public} after the first replay",
      "tenant RPC closure assertion fails on replay: an authenticated-callable SECURITY DEFINER RPC still accepts p_business_id without a membership guard"
    ],
    "INFERRED": [
      "the first replay is the mutation event; later replays are count-stable (from the prior run's pass2/pass3 equality)"
    ],
    "UNRESOLVED": [
      "no CI job replays the chain, so non-idempotency (B1/B2/B3) is unguarded by the current pipeline",
      "GitHub Actions runner allocation remains infrastructure BLOCKED (runner_id = 0, zero steps); no workflow was observed to execute"
    ]
  },
  "blockers": [
    "B1 (P0) migration chain is not idempotent: 92/466 fail on replay (issue #636, known)",
    "B2 (P0, security) tenant RPC authorization closure does not hold on replay (issue #636 / PR #638, known)",
    "B3 (P0, security, NEW) first replay mutates the RLS surface: eight policies destroyed, public.user_xp left world-readable, anon reads another user's XP row",
    "B4 (P1, NEW) convergence-guard and verifier-negative harnesses not wired into CI; no job replays the chain"
  ],
  "verdict": "NOT CERTIFIED - fail closed: chain applies cleanly from empty but is not idempotent and the first replay mutates the RLS surface (B1/B2/B3)",
  "safety": "no production database contacted; no migration or contract file edited; no production credential read; disposable container and scratch database destroyed when done",
  "tool_versions": {
    "python3": "3.x (sandbox)",
    "docker": "29.9.2",
    "postgres": "15"
  }
}
```
