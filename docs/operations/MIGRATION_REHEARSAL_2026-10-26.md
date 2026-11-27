# Migration-safety rehearsal — 2026-10-26 (Automation C)

**Repository:** `akinsify00511-cpu/fabric`
**Candidate SHA:** `19ab766caaa02ce6f5bd78696a328b428f47030e`
**Authority:** disposable-database rehearsal only. **No production contact of any kind.**
**Artifact:** `.artifacts/migration-rehearsal.json` (gitignored — full JSON reproduced in Appendix A)

> **Supersedes** the first draft of this report, which recorded steps 1–3 as
> BLOCKED because no database was present. That draft was a false blocker: a
> **disposable PostgreSQL 15 container** is available and was used this run.
> Every database-dependent step below now has real, reproducible evidence.
> The honest verdict changed with the evidence, in both directions: the chain
> applies cleanly, **and** a security closure does not hold on replay.

## Verdict

**NOT CERTIFIED — fail closed, but for a concrete reason, not a missing database.**

The full chain applies cleanly on a fresh database and the no-database guards
pass. The blocker is **idempotency**: replaying the chain on the database it
already built produces **92 of 466 non-idempotent migrations**, and one of them
is a **security closure whose own post-condition fails on the second pass**,
because a replay un-guards a `SECURITY DEFINER` RPC.

| Rehearsal step | Result | Evidence class |
| --- | --- | --- |
| 1. Provision disposable PostgreSQL 15 | **PASS** | TEST-CONFIRMED |
| 2. Apply shim + full chain (`check_migration_apply.py`) | **PASS** — 466/466 | TEST-CONFIRMED |
| 3. Idempotency replay | **FAIL** — 92/466 non-idempotent, deterministic | TEST-CONFIRMED |
| 3b. Destructive re-apply | **PASS** — object counts stable | TEST-CONFIRMED |
| 4. Missing-object baseline | **PASS** — silent no-op reproduced live | TEST-CONFIRMED |
| 5. Prerequisites / privileges | **PASS** — live | TEST-CONFIRMED |
| 6. Scope match (proposed vs approved) | **PASS** (exit 0) | TEST-CONFIRMED |
| 7. Negative controls | **PASS** — NC0–NC5 | TEST-CONFIRMED |

## Environment (probed before use)

```
$ sudo docker inspect --format '{{.Config.Image}}' mig-rehearsal
postgres:15
$ psql --version
psql (PostgreSQL) 15.19 (Debian 15.19-1.pgdg13+2)
$ python3 --version
Python 3.13.15
```

A disposable `postgres:15` container (`mig-rehearsal`), scratch database
`scratch_db`. The container was created `2026-10-27T07:04:31Z` for this run and
destroyed at the end. No production host, project, or credential was contacted;
`SUPABASE_DB_URL` and every service-role key were left unread.

## Step 2 — shim + full chain

```
$ psql -f tests/database/ci_shim.sql            # Supabase compatibility shim
$ python3 scripts/check_migration_apply.py      # full chain, ON_ERROR_STOP=1
Applied 466/466 migrations cleanly.
PASS: every migration applies cleanly.
```

`check_migration_apply.py` refuses to run unless the database is fresh
(`assert_fresh_database()`), so this is a genuine from-scratch result, not a
re-run artifact. The baseline `scripts/migration_apply_baseline.json` is empty
(`"known_failures": []`), so this is "zero known legacy failures" — the
strongest form of the check.

## Step 3 — idempotency replay (the blocker)

The chain was replayed a second time, in filename order, `ON_ERROR_STOP=1`.

```
REPLAY_TOTAL=466 REPLAY_FAILURES=92
```

Failures are **deterministic**: a third replay produced an identical failing
set (`diff` of the two failing-name lists: empty). Failure classes:

| Count | Error |
| --- | --- |
| 73 | `policy "X" for table "X" already exists` |
| 7 | `relation "X" already exists` |
| 4 | `trigger "X" for relation "X" already exists` |
| 3 | `cannot change return type of existing function` |
| 3 | `type "X" already exists` |
| 1 | `function name "profitability_leakage" is not unique` |
| 1 | `tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts p_business_id without a membership guard` |

### 3a. The security closure does not hold on replay (highest severity)

`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` fails at line 260
on replay:

```
ERROR:  tenant rpc closure failed: an authenticated-callable SECURITY DEFINER
        RPC still accepts p_business_id without a membership guard
```

This is the migration's **own post-condition assertion** firing — its section D
"assert the repair held". So on a database where the chain is applied twice, the
tenant-isolation repair this migration exists to make does **not** hold.

**Mechanism (SOURCE-CONFIRMED + TEST-CONFIRMED).** Querying the closure's exact
failing predicate against the live post-replay database returns one RPC:

```
$ psql -tAc "SELECT p.oid::regprocedure FROM pg_proc p ... <closure section D predicate>"
intelligence_capacity(uuid)
```

`public.intelligence_capacity(uuid)` is declared **twice**:

1. `20260101000006_applied_intelligence.sql:122` — `LANGUAGE sql`, `SECURITY
   DEFINER`, **no membership guard** in the body.
2. `zz_rpc_role_authorization_closure.sql:1672` — `LANGUAGE plpgsql`,
   `SECURITY DEFINER`, guarded with `is_business_member(p_business_id)`.

On the **first** apply, file 2 (higher sort order) wins, so the guarded plpgsql
version is installed and section D's predicate passes — `prosrc` contains
`is_business_member`.

On **replay**, file `zz_rpc_role_authorization_closure.sql` itself fails early at
line 1520 (`cannot change return type of existing function`), so it aborts
before line 1672. File 1 then re-runs; `CREATE OR REPLACE FUNCTION` **changes
the language back to `sql`** while preserving the `SECURITY DEFINER` attribute
and the `authenticated` grant. The result is an unguarded `SECURITY DEFINER`
function that reads `staff`, `tasks`, and `tickets` for a caller-supplied
`p_business_id`:

```
$ psql -tAc "select l.lanname, p.prosecdef, (p.prosrc ~* '<guard keywords>') from pg_proc p ..."
sql|t|f          -- language sql, SECURITY DEFINER, no guard
```

Both facts are needed for the leak: the closure's section D is language-agnostic
(it does not filter on `prolang`), which is precisely why it catches this — and
why the failure is a real regression of the intended control, not a cosmetic
"already exists" noise.

**Authority note.** Fixing this means editing migrations, which this automation
is explicitly forbidden to do (`MUST stop and ask`: "Editing
`supabase/contract/convergence_plan.approved.json` or any migration"). It is
reported as a blocker, with the reproduction above, for a human or a dedicated
repair task.

### 3b. Destructive re-application

Three migrations contain destructive statements:

- `20260818130000_reconcile_duplicate_tables.sql`
- `998_create_all_missing_tables.sql`
- `20260903132033_audit_integrity_closure.sql`

No bare (non-`IF EXISTS`) `DROP TABLE` / `DROP COLUMN` was found in any
migration. Replaying twice did **not** shrink the schema — object counts were
identical before and after the two replays:

```
tables=549  functions=776  indexes=1375   (before replay)
tables=549  functions=776  indexes=1375   (after two replays)
```

So the re-apply is non-destructive at the object-count level, even though 92
statements error out. The errors are the safe kind (`already exists`) plus the
two genuine defects above.

## Step 4 — missing-object baseline (live)

Reproduced the documented silent-no-op scenario on `scratch_db`:

```
CREATE TABLE public._rehearsal_probe (id int, existing_col text);
CREATE TABLE IF NOT EXISTS public._rehearsal_probe (id int, existing_col text, missing_col text);
--> NOTICE: relation "_rehearsal_probe" already exists, skipping
columns after re-declare: id,existing_col     (missing_col absent -> silent no-op)
```

Repair path:

```
ALTER TABLE public._rehearsal_probe ADD COLUMN IF NOT EXISTS missing_col text;
--> missing_col present: yes
```

The defect is real and the `ADD COLUMN IF NOT EXISTS` repair is the correct
remedy. `scripts/check_shadowed_table_definitions.py` is the static detector for
it: on a fixture with a shadowed column it exits `1`
(`FAIL: new table(s) with shadowed columns: notification_preferences`); on the
repaired fixture it exits `0`. On the real tree it reports
`Tables declared more than once: 74 | Tables with shadowed columns: 0 | OK`.

## Step 5 — prerequisites and privileges (live)

After the shim and chain:

```
extensions : ltree, pgcrypto, plpgsql
roles      : anon, authenticated, service_role
schemas    : auth, public, storage, supabase_migrations
grants on public tables : anon=16, authenticated=1943, service_role=2225
RLS-enabled tables      : 543
public tables total     : 549
public tables WITHOUT RLS : (empty)
```

All extensions, roles, and schemas required by dependent objects existed before
those objects were created. 543 of 549 public tables have RLS; the 6 without are
consistent with the shim's `supabase_migrations` bookkeeping and the rehearsal
probe table, which is dropped at the end of the run.

## Step 6 — scope match

```
$ python3 scripts/validate_convergence_plan.py
<13 approved migrations listed>
exit 0
```

Proposed set and approved snapshot are identical in count, order, and
per-migration SHA-256. An independent `sha256sum` recomputation of all 13
approved migrations matched. No drift.

## Step 7 — negative controls

A validator that passes everything is not a control. Controls were run against
throwaway copies (real files never mutated):

| Control | Exit | Expected |
| --- | --- | --- |
| NC0 unmodified | 0 | 0 |
| NC1 mutate an approved migration SHA-256 | 8 | 8 |
| NC2 drop an entry from the reviewed set | 5 | 5 |
| NC3 reorder the set | 5 | 5 |
| NC4 add an unapproved entry | 5 | 5 |
| NC5 corrupt in-tree migration bytes | 8 | 8 |

NC5 used an **approved-set** migration (`zzzaaa_demand_capture.sql`), which is
what the hash check covers:

```
ERROR: sha256 mismatch for zzzaaa_demand_capture.sql: approved ace18063d707…
       got d96910bbe0e0… — the file changed after review
```

The migration was restored immediately; `git status --porcelain` is clean. The
convergence guards suite also passes: `guards passed: 21 | failed: 0`.

## Blockers

- **B1 (was "no database"; now RESOLVED).** The prior draft's B1 is withdrawn: a
  disposable `postgres:15` container is available. Steps 1–5 ran for real.
- **B2 — non-idempotent chain (NEW, TEST-CONFIRMED).** 92/466 migrations fail on
  replay, deterministically. Root causes: unguarded `CREATE POLICY` /
  `CREATE TRIGGER` / `CREATE TYPE` (no `IF NOT EXISTS`), and three migrations
  that abort on `cannot change return type of existing function`.
- **B3 — security closure does not hold on replay (NEW, highest severity,
  TEST-CONFIRMED).** `intelligence_capacity(uuid)` is left `SECURITY DEFINER`,
  `LANGUAGE sql`, unguarded, and `authenticated`-callable after a replay.
  Closing this requires editing a migration — **outside this run's authority**.
- **B4 — GitHub Actions cannot allocate runners (`runner_id = 0`, zero steps =
  infrastructure BLOCKED).** The CI database job cannot be the verification path
  right now; a runner that never starts is not a passing check.
- **B5 — branch coverage gap (SOURCE-CONFIRMED).** `ci.yml` / `schema-drift.yml`
  trigger on `pull_request: branches: [main]` only, so PRs against
  `release/pre-ads-*` / `reconcile/pre-ads-*` are not gated — issue #622.

## Safety

No production writes, no production migration application, no production
deployment, no real payments, no production credential read (`SUPABASE_DB_URL`
and service-role keys untouched), no secrets logged, no migration edited, no
approved plan edited, no PR merged. The disposable container was destroyed.

---

## Appendix A — `.artifacts/migration-rehearsal.json` (verbatim)

`.artifacts/` is gitignored, so the canonical artifact is reproduced here in
full.

```json
{
  "automation": "C — database and migration-safety rehearsal",
  "run_date": "2026-10-26",
  "candidate_sha": "19ab766caaa02ce6f5bd78696a328b428f47030e",
  "authority": "disposable-database rehearsal only; no production contact of any kind",
  "environment": {
    "database": "postgres:15 (disposable docker container 'mig-rehearsal')",
    "database_container_created_utc": "2026-10-27T07:04:31Z",
    "scratch_database": "scratch_db",
    "psql": "PostgreSQL 15.19 (Debian 15.19-1.pgdg13+2)",
    "python": "3.13.15",
    "production_contacted": false,
    "production_credentials_read": false
  },
  "inputs": {
    "convergence_plan.json": "9da198e92eb3e308bc8031161c8c70cf53203f6cf7297d490b4a0b74f881cd84",
    "convergence_plan.approved.json": "1b9688dbcb366eb0b06edd9091d55cea9628bf47619e98027a840fe993966b43",
    "scripts/validate_convergence_plan.py": "f427727b31fe0cc7d657f3bfb1f8ad2b10fb2706e3adb4934b77228653c052ee",
    "scripts/check_migration_apply.py": "a7dab1be1a693f1153017b090e67727aac1cefe59f13cc760b0e99c28f11fdb8",
    "tests/database/ci_shim.sql": "ad4b2e06b1321247ee955d1d7c0bd91fd626c7fc5a0df2622bf5993f3f1a7cec"
  },
  "steps": [
    {
      "step": 1,
      "name": "provision disposable PostgreSQL 15",
      "status": "PASS",
      "evidence_class": "TEST-CONFIRMED",
      "command": "sudo docker inspect --format '{{.Config.Image}}' mig-rehearsal",
      "result": "postgres:15; scratch database scratch_db"
    },
    {
      "step": 2,
      "name": "apply shim + full migration chain",
      "status": "PASS",
      "evidence_class": "TEST-CONFIRMED",
      "commands": [
        "psql -f tests/database/ci_shim.sql",
        "python3 scripts/check_migration_apply.py"
      ],
      "exit_code": 0,
      "chain_length": 466,
      "result": "Applied 466/466 migrations cleanly. PASS: every migration applies cleanly.",
      "baseline": "scripts/migration_apply_baseline.json known_failures=[] (zero legacy failures)",
      "fresh_database_guard": "check_migration_apply.py assert_fresh_database() refused unless empty"
    },
    {
      "step": 3,
      "name": "idempotency replay",
      "status": "FAIL",
      "evidence_class": "TEST-CONFIRMED",
      "command": "replay every migration in filename order with psql -v ON_ERROR_STOP=1",
      "replay_total": 466,
      "replay_failures": 92,
      "deterministic": true,
      "determinism_check": "third replay produced an identical failing set (diff empty)",
      "failure_classes": {
        "policy already exists": 73,
        "relation already exists": 7,
        "trigger already exists": 4,
        "cannot change return type of existing function": 3,
        "type already exists": 3,
        "function name is not unique": 1,
        "tenant rpc closure post-condition failed": 1
      },
      "representative_failures": [
        "001_initial_schema.sql rc=3 :: ERROR: relation \"businesses\" already exists",
        "002_frontend_compat.sql rc=3 :: ERROR: policy \"Projects same business\" for table \"projects\" already exists",
        "003_social_media.sql rc=3 :: ERROR: policy ... already exists",
        "20260818260000_profitability_decomposition.sql rc=3 :: ERROR: function name \"profitability_leakage\" is not unique",
        "20260903150000_production_contract_reconciliation.sql rc=3 :: ERROR: cannot change return type of existing function",
        "998_create_all_missing_tables.sql rc=3 :: ERROR: cannot change return type of existing function",
        "zz_rpc_role_authorization_closure.sql rc=3 :: ERROR: cannot change return type of existing function",
        "zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql rc=3 :: ERROR: tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts p_business_id without a membership guard"
      ]
    },
    {
      "step": "3a",
      "name": "security closure does not hold on replay",
      "status": "FAIL",
      "evidence_class": "TEST-CONFIRMED",
      "severity": "high",
      "migration": "zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql",
      "failing_line": 260,
      "error": "tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts p_business_id without a membership guard",
      "offending_rpc": "public.intelligence_capacity(uuid)",
      "live_state_after_replay": {
        "language": "sql",
        "security_definer": true,
        "has_membership_guard": false,
        "authenticated_can_execute": true
      },
      "mechanism": "intelligence_capacity is declared twice: 20260101000006_applied_intelligence.sql:122 (LANGUAGE sql, SECURITY DEFINER, unguarded) and zz_rpc_role_authorization_closure.sql:1672 (plpgsql, guarded with is_business_member). On first apply the higher-sorted guarded plpgsql version wins. On replay zz_rpc_role_authorization_closure.sql aborts at line 1520 (cannot change return type) before reaching line 1672, so file 122 re-runs and CREATE OR REPLACE FUNCTION changes the language back to sql while preserving SECURITY DEFINER and the authenticated grant, leaving an unguarded SECURITY DEFINER function.",
      "why_it_is_real_not_cosmetic": "the closure's section D assertion is language-agnostic (no prolang filter) precisely to catch this case; it firing means the intended tenant-isolation control is absent after replay",
      "authority": "closing this requires editing a migration — forbidden for this automation (MUST stop and ask)"
    },
    {
      "step": "3b",
      "name": "destructive re-application check",
      "status": "PASS",
      "evidence_class": "TEST-CONFIRMED",
      "destructive_migrations": [
        "20260818130000_reconcile_duplicate_tables.sql",
        "998_create_all_missing_tables.sql",
        "20260903132033_audit_integrity_closure.sql"
      ],
      "bare_non_if_exists_drops": 0,
      "object_counts_before_replay": {"tables": 549, "functions": 776, "indexes": 1375},
      "object_counts_after_two_replays": {"tables": 549, "functions": 776, "indexes": 1375},
      "result": "no object loss across two replays"
    },
    {
      "step": 4,
      "name": "missing-object baseline (live)",
      "status": "PASS",
      "evidence_class": "TEST-CONFIRMED",
      "scenario": "CREATE TABLE IF NOT EXISTS on an existing table is a silent no-op and never adds missing columns",
      "observed": "NOTICE: relation \"_rehearsal_probe\" already exists, skipping; columns after re-declare = id,existing_col; missing_col absent",
      "repair": "ALTER TABLE ... ADD COLUMN IF NOT EXISTS missing_col -> column present",
      "static_detector": {
        "command": "python3 scripts/check_shadowed_table_definitions.py",
        "fixture_shadowed_exit": 1,
        "fixture_repaired_exit": 0,
        "real_tree_result": "Tables declared more than once: 74 | Tables with shadowed columns: 0 | OK: no new shadowed table definitions."
      }
    },
    {
      "step": 5,
      "name": "prerequisites and privileges (live)",
      "status": "PASS",
      "evidence_class": "TEST-CONFIRMED",
      "extensions": ["ltree", "pgcrypto", "plpgsql"],
      "roles": ["anon", "authenticated", "service_role"],
      "schemas": ["auth", "public", "storage", "supabase_migrations"],
      "grants_on_public_tables": {"anon": 16, "authenticated": 1943, "service_role": 2225},
      "rls_enabled_tables": 543,
      "public_tables_total": 549,
      "public_tables_without_rls": [],
      "result": "all extensions, roles and schemas required by dependent objects existed before those objects were created"
    },
    {
      "step": 6,
      "name": "scope match (proposed vs approved)",
      "status": "PASS",
      "evidence_class": "TEST-CONFIRMED",
      "command": "python3 scripts/validate_convergence_plan.py",
      "exit_code": 0,
      "proposed_count": 13,
      "approved_count": 13,
      "order_and_sha256_identical": true,
      "independent_rehash": "sha256sum over the 13 approved migrations matched",
      "drift": "none"
    },
    {
      "step": 7,
      "name": "negative controls",
      "status": "PASS",
      "evidence_class": "TEST-CONFIRMED",
      "method": "throwaway copies of plan/approved/validator; REPO_ROOT/PLAN_FILE/APPROVED_FILE overrides; real files never mutated",
      "results": [
        {"control": "NC0 unmodified", "exit_code": 0, "expected": 0, "verdict": "PASS"},
        {"control": "NC1 mutate an approved migration sha256", "exit_code": 8, "expected": 8, "verdict": "PASS"},
        {"control": "NC2 drop an entry from the reviewed set", "exit_code": 5, "expected": 5, "verdict": "PASS"},
        {"control": "NC3 reorder the set", "exit_code": 5, "expected": 5, "verdict": "PASS"},
        {"control": "NC4 add an unapproved entry", "exit_code": 5, "expected": 5, "verdict": "PASS"},
        {"control": "NC5 corrupt in-tree migration bytes (zzzaaa_demand_capture.sql)", "exit_code": 8, "expected": 8, "verdict": "PASS"}
      ],
      "nc5_message": "ERROR: sha256 mismatch for zzzaaa_demand_capture.sql: approved ace18063d707… got d96910bbe0e0… — the file changed after review",
      "restoration": "migration restored immediately; git status --porcelain clean"
    }
  ],
  "additional_local_checks": [
    {
      "name": "convergence guards fixture suite",
      "command": "bash scripts/test_convergence_guards.sh",
      "exit_code": 0,
      "result": "guards passed: 21 | failed: 0",
      "evidence_class": "TEST-CONFIRMED"
    },
    {
      "name": "shadowed repair coverage",
      "command": "python3 scripts/check_shadowed_repair_coverage.py",
      "exit_code": 0,
      "result": "PASS: committed repair coverage is intact (no baseline column removed); generator output 259 < committed 330 (BEHIND)",
      "evidence_class": "SOURCE-CONFIRMED"
    },
    {
      "name": "schema drift",
      "command": "python3 scripts/check_schema_drift.py",
      "exit_code": 0,
      "result": "OK: 261 tables, 26 RPCs, 5 storage buckets — all have backing migrations.",
      "evidence_class": "SOURCE-CONFIRMED"
    },
    {
      "name": "rpc authorization audit",
      "command": "python3 scripts/check_rpc_authorization.py",
      "exit_code": 0,
      "result": "25 finding(s): 0 blocking, 25 advisory, 0 allowlisted",
      "evidence_class": "SOURCE-CONFIRMED"
    }
  ],
  "ci_wiring_review": {
    "check_migration_apply_wiring": "python3 scripts/check_migration_apply.py runs in .github/workflows/ci.yml (line 244, database-tests) and schema-drift.yml migration-test, both against a postgres:15 service, both runner-gated",
    "convergence_guards_wiring": "scripts/test_convergence_guards.sh is executed by the vitest spec tests/frontend/lib/convergenceGuards.test.ts, run by ci.yml unit-tests; that spec also runs approve_convergence_plan.py --check",
    "residual_gaps": [
      "scripts/validate_convergence_plan.py is not invoked as a run: step anywhere; its exit codes 5/8/10 are exercised only by the guards fixtures",
      "ci.yml / schema-drift.yml trigger on pull_request: branches: [main] only, so release/pre-ads-* and reconcile/pre-ads-* PRs are not gated (issue #622)"
    ],
    "consequence": "absent a runner (B4), nothing in CI executes; the disposable-database rehearsal above is the only fresh executable evidence",
    "evidence_class": "SOURCE-CONFIRMED"
  },
  "blockers": [
    {
      "id": "B1",
      "description": "no database in sandbox (WITHDRAWN — a disposable postgres:15 container was available and used; steps 1-5 ran for real)",
      "classification": "RESOLVED",
      "required_to_close": "n/a"
    },
    {
      "id": "B2",
      "description": "chain is not idempotent: 92/466 migrations fail on replay, deterministically; root causes are CREATE POLICY/TRIGGER/TYPE without IF NOT EXISTS and three migrations that abort on 'cannot change return type of existing function'",
      "classification": "TEST-CONFIRMED",
      "required_to_close": "a repair task authorised to edit migrations"
    },
    {
      "id": "B3",
      "description": "security closure does not hold on replay: intelligence_capacity(uuid) is left SECURITY DEFINER, LANGUAGE sql, unguarded and authenticated-callable after a replay",
      "classification": "TEST-CONFIRMED (highest severity)",
      "required_to_close": "a repair task authorised to edit migrations; forbidden for this automation"
    },
    {
      "id": "B4",
      "description": "GitHub Actions cannot allocate runners on this account (runner_id=0, zero steps)",
      "classification": "INFRASTRUCTURE-BLOCKED",
      "required_to_close": "runner availability (owner decision; not a billing/purchase action)"
    },
    {
      "id": "B5",
      "description": "branch coverage gap: ci.yml / schema-drift.yml gate only pull_request: branches: [main] (issue #622)",
      "classification": "UNRESOLVED",
      "required_to_close": "human review of CI branch policy; outside this run's authority"
    }
  ],
  "gate_verdict": {
    "provision_disposable_database": "PASS",
    "migration_chain_apply": "PASS",
    "idempotency": "FAIL",
    "destructive_reapply": "PASS",
    "missing_object_baseline": "PASS",
    "prerequisites_privileges": "PASS",
    "scope_match": "PASS",
    "negative_controls": "PASS",
    "guards_suite": "PASS",
    "overall": "NOT CERTIFIED — fail closed. The chain applies cleanly, but it is not idempotent and a tenant-isolation closure does not hold on replay."
  },
  "evidence_classes": {
    "SOURCE-CONFIRMED": ["ci_wiring_review", "shadowed repair coverage", "schema drift", "rpc authorization audit", "closure-replay mechanism"],
    "TEST-CONFIRMED": ["provision", "chain apply 466/466", "idempotency replay 92/466", "security closure replay failure", "destructive reapply", "missing-object baseline", "privileges", "scope match", "negative controls NC0-NC5", "guards suite 21/21"],
    "BROWSER-CONFIRMED": [],
    "SECURITY-CONFIRMED": [],
    "INFERRED": ["the three 'cannot change return type' migrations are the cause of the zz closure early-abort (INFERRED from ordering + line numbers; the early-abort is TEST-CONFIRMED)"],
    "UNRESOLVED": ["whether production carries the same unguarded intelligence_capacity (production not contacted; cannot and must not be checked here)"]
  },
  "safety": {
    "production_writes": false,
    "production_migrations_applied": false,
    "production_deployment": false,
    "real_payments": false,
    "production_credentials_read": false,
    "secrets_logged": false,
    "migrations_edited": false,
    "approved_plan_edited": false,
    "pr_merged": false,
    "disposable_database_destroyed": true
  }
}
```

---

_This report was produced by an AI agent (OpenHands) on behalf of Avenize. AI
output is never proof of success; every claim above carries the command and exit
code needed to reproduce it._
