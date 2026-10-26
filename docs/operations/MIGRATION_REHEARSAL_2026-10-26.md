# Migration-safety rehearsal — 2026-10-26 (Automation C)

**Repository:** `akinsify00511-cpu/fabric`
**Candidate SHA:** `19ab766caaa02ce6f5bd78696a328b428f47030e`
**Authority:** disposable-database rehearsal only. **No production contact of any kind.**
**Artifact:** `.artifacts/migration-rehearsal.json`

## Verdict

**NOT CERTIFIED — fail closed.** The database-dependent steps of this rehearsal
could not run, so they are recorded as **BLOCKED**, never as PASS. The checks
that need no database all pass, and their negative controls genuinely fail.

| Rehearsal step | Result |
| --- | --- |
| 1. Provision disposable PostgreSQL 15 | **BLOCKED** — no database in sandbox |
| 2. Apply shim + full chain (`check_migration_apply.py`) | **BLOCKED** — requires `psql` |
| 3. Idempotency replay | **BLOCKED** — requires a live database |
| 4. Missing-object baseline | **PARTIAL** — DB rehearsal BLOCKED; detector control TEST-CONFIRMED |
| 5. Prerequisites / privileges | **PARTIAL** — DB rehearsal BLOCKED; static audit SOURCE-CONFIRMED |
| 6. Scope match (proposed vs approved) | **PASS** (exit 0) |
| 7. Negative controls | **PASS** (mutate/drop/reorder all fail as required) |

## Environment probe (before any check)

```
$ pg_isready ; psql -c 'select 1'
bash: pg_isready: command not found
bash: psql: command not found
```

No PostgreSQL or Supabase server is present. Per the environment contract no
database was installed and no `tests/database/*.sql` suite was run. A missing
database is a **verification gap to report**, not a pass.

## What passed, with evidence

**Scope match (step 6).** `python3 scripts/validate_convergence_plan.py` → exit
`0`. Proposed set and approved snapshot are both 13 migrations, identical in
order and per-migration SHA-256. An independent `sha256sum` recomputation of all
13 approved migrations matched. No drift.

**Negative controls (step 7).** A validator that passes everything is not a
control, so the validator was pointed at throwaway copies of the plan, the
approved snapshot and itself (the real files were never mutated):

| Control | Exit | Expected |
| --- | --- | --- |
| unmutated | 0 | 0 |
| mutate a migration SHA-256 | 8 | 8 |
| drop an entry | 5 | 5 |
| reorder the set | 5 | 5 |

**Guards suite.** `bash scripts/test_convergence_guards.sh` → `guards passed:
21 | failed: 0`. These build disposable fixtures with no database and no network
and finish in seconds. 21 controlled failure modes, including unparseable plan,
empty set without live proof, duplicate entries, unapproved entry, hash changed
after review, and path traversal.

**Missing-object detector (step 4).** The documented silent-no-op scenario — an
existing table re-declared with `CREATE TABLE IF NOT EXISTS`, which never adds
missing columns — was rehearsed on a disposable fixture (no database needed).
`scripts/check_shadowed_table_definitions.py` returned exit `1` and reported the
two shadowed columns; the same fixture repaired with `ALTER TABLE ... ADD COLUMN
IF NOT EXISTS` returned exit `0`. The detector catches the defect and clears on
the repair path.

**Prerequisites / privileges (step 5, static).** Every optional extension
(`pg_net`, `pg_cron`, `postgis`) is created inside a guarded `DO $$ ... EXCEPTION
WHEN OTHERS $$` block or gated on `pg_available_extensions`, so absence is a
no-op. `tests/database/ci_shim.sql` supplies the roles (`anon`, `authenticated`,
`service_role`), the `auth`/`storage`/`supabase_migrations` schemas and
`pgcrypto` that the chain depends on. The runtime behaviour of this could not be
rehearsed without a database.

## Blockers

1. **B1 — no database in sandbox.** Steps 1–3 and the database level of 4–5 are
   BLOCKED. Closing this needs a runner with PostgreSQL 15.
2. **B2 — runner allocation.** GitHub Actions cannot allocate runners on this
   account (`runner_id = 0`, zero steps = infrastructure BLOCKED). A workflow
   that did not execute is not a passing check.
3. **B3 — CI branch-coverage gap (SOURCE-CONFIRMED).** The convergence guards
   suite and the approved-snapshot match check **do run in CI**, but only for
   `pull_request` targeting `main`. `scripts/test_convergence_guards.sh` is
   executed by `tests/frontend/lib/convergenceGuards.test.ts`, which
   `vitest.config.ts` includes (`tests/**/*.{test,spec}.{ts,tsx}`) and which
   `.github/workflows/ci.yml` runs in the `unit-tests` job via
   `npm run test:unit -- --coverage`; the same spec also runs
   `python3 scripts/approve_convergence_plan.py --check`. The residual gap is
   that both `ci.yml` and `schema-drift.yml` trigger on
   `pull_request: branches: [main]`, so PRs based on `release/pre-ads-*` /
   `reconcile/pre-ads-*` are not gated — this is the concern of issue #622 and
   is a release-process decision outside this run's authority.

   *(Correction: an earlier read of this run stated the validators were
   "never executed by any CI job step". That was wrong — they reach CI through
   the vitest unit-tests job, not through `schema-drift.yml`, where they appear
   only as `paths:` filters.)*
4. **B4 — runner-gated migration job.** `python3 scripts/check_migration_apply.py`
   does run in `.github/workflows/ci.yml` (`database-tests`) and in
   `schema-drift.yml` (`migration-test`), but both are gated on runner
   allocation. Absent a runner, the migration chain and the convergence set are
   effectively ungated in CI. This overlaps issues #614 (provenance) and #622
   (branch triggers); no workflow change was made —
   widening a shared CI trigger is a release-process decision outside this run's
   authority.

## Evidence classes

- **SOURCE-CONFIRMED:** CI wiring review; static prerequisites/privileges audit;
  shadowed table definitions; shadowed repair coverage.
- **TEST-CONFIRMED:** scope match; negative controls; guards suite 21/21;
  missing-object detector fixture; approved-snapshot match
  (`approve_convergence_plan.py --check` exit 0) and its negative controls
  (drop entry → exit 1; mutate sha256 → exit 1).
- **INFERRED:** the chain *would* apply cleanly — deliberately **not** claimed as
  verified.
- **UNRESOLVED:** chain apply; idempotency replay; DB-level missing-object
  rehearsal; DB-level privileges.

## Safety

No production writes, no production migrations, no production credentials read,
no secrets logged, no migration edited, no approved plan edited.

## Appendix — machine-readable artifact (`.artifacts/migration-rehearsal.json`)

The canonical artifact lives at `.artifacts/migration-rehearsal.json`, which is
`gitignore`d by design. Its full content is reproduced here so the evidence is
versioned with this report.

```json
{
  "automation": "C — Database and migration safety rehearsal",
  "repository": "akinsify00511-cpu/fabric",
  "owner": "Avenize",
  "generated_at_utc": "2026-10-26T07:05:00Z",
  "candidate_sha": "19ab766caaa02ce6f5bd78696a328b428f47030e",
  "authority": "disposable-database rehearsal only; NO production writes performed",
  "production_contact": false,

  "environment": {
    "tool_versions": {
      "python3": "3.13.15",
      "psql": "ABSENT",
      "pg_isready": "ABSENT",
      "docker_binary": "/usr/bin/docker (daemon not started; not used — no DB install permitted)"
    },
    "database_available": false,
    "database_probe": {
      "command": "pg_isready ; psql -c 'select 1'",
      "exit_code": 127,
      "result": "command not found — no PostgreSQL/Supabase server in sandbox",
      "action": "BLOCKED (no database in sandbox). Per environment contract, no install attempted."
    },
    "input_hashes_sha256": {
      "supabase/contract/convergence_plan.json": "9da198e92eb3e308bc8031161c8c70cf53203f6cf7297d490b4a0b74f881cd84",
      "supabase/contract/convergence_plan.approved.json": "1b9688dbcb366eb0b06edd9091d55cea9628bf47619e98027a840fe993966b43",
      "scripts/validate_convergence_plan.py": "f427727b31fe0cc7d657f3bfb1f8ad2b10fb2706e3adb4934b77228653c052ee",
      "scripts/check_migration_apply.py": "a7dab1be1a693f1153017b090e67727aac1cefe59f13cc760b0e99c28f11fdb8",
      "scripts/test_convergence_guards.sh": "28944dde929c2b6d5d56ae9267ad45029d73483302fd5b07f8aceb593a2486be",
      "scripts/check_shadowed_table_definitions.py": "76c09dd100e63040b550943893e317c3fdf46a86f620e39bc4727f425a7e5b33",
      "tests/database/ci_shim.sql": "ad4b2e06b1321247ee955d1d7c0bd91fd626c7fc5a0df2622bf5993f3f1a7cec"
    }
  },

  "chain": {
    "migration_count": 466,
    "migration_dir": "supabase/migrations",
    "shim": "tests/database/ci_shim.sql",
    "apply_tool": "python3 scripts/check_migration_apply.py"
  },

  "steps": [
    {
      "step": 1,
      "name": "Provision clean disposable PostgreSQL 15 database",
      "status": "BLOCKED",
      "reason": "no database in sandbox; DB install prohibited by environment contract",
      "evidence_class": "UNRESOLVED"
    },
    {
      "step": 2,
      "name": "Apply shim then complete migration chain (check_migration_apply.py)",
      "status": "BLOCKED",
      "reason": "requires psql + a live database; neither is present",
      "command": "python3 scripts/check_migration_apply.py",
      "exit_code": null,
      "evidence_class": "UNRESOLVED",
      "note": "Not reported as PASS. Chain is the artifact under test and was not modified."
    },
    {
      "step": 3,
      "name": "Idempotency — replay the chain a second time",
      "status": "BLOCKED",
      "reason": "requires a live database",
      "evidence_class": "UNRESOLVED"
    },
    {
      "step": 4,
      "name": "Missing-object baseline rehearsal (CREATE TABLE IF NOT EXISTS is a silent no-op)",
      "status": "PARTIAL",
      "db_level_rehearsal": "BLOCKED (no database)",
      "detector_control": {
        "status": "TEST-CONFIRMED",
        "method": "disposable fixture repo; scripts/check_shadowed_table_definitions.py",
        "negative_case": {
          "fixture": "two migrations, both CREATE TABLE IF NOT EXISTS notification_preferences; later one adds in_app_email, sms_opt_in",
          "exit_code": 1,
          "output": "FAIL: new table(s) with shadowed columns: notification_preferences (in_app_email, sms_opt_in)"
        },
        "positive_case": {
          "fixture": "same table repaired with ALTER TABLE ... ADD COLUMN IF NOT EXISTS",
          "exit_code": 0,
          "output": "OK: no new shadowed table definitions."
        },
        "conclusion": "the static detector genuinely catches the silent-no-op scenario and clears on the documented repair path"
      }
    },
    {
      "step": 5,
      "name": "Prerequisites and privileges (extensions, roles, grants)",
      "status": "PARTIAL",
      "db_level_rehearsal": "BLOCKED (no database)",
      "static_audit": {
        "status": "SOURCE-CONFIRMED",
        "extensions_created": ["pgcrypto", "ltree (via shim)", "pg_net (guarded)", "pg_cron (guarded)", "postgis (guarded)"],
        "guarding": "all optional extensions created inside DO $$ ... EXCEPTION WHEN OTHERS $$ blocks, or gated on pg_available_extensions; absence is a no-op",
        "roles_referenced": {"public": 1648, "authenticated": 952, "service_role": 74, "anon": 57, "postgres": 5},
        "shim_provisions_roles": ["anon", "authenticated", "service_role", "auth schema", "storage schema", "supabase_migrations schema"],
        "note": "shim exists precisely to satisfy role/schema/extension prerequisites on a bare postgres:15; not executed here"
      }
    },
    {
      "step": 6,
      "name": "Scope match — proposed set vs approved snapshot (order + sha256)",
      "status": "PASS",
      "evidence_class": "TEST-CONFIRMED",
      "command": "python3 scripts/validate_convergence_plan.py",
      "exit_code": 0,
      "proposed_set_length": 13,
      "approved_set_length": 13,
      "exact_match_order_inclusive": true,
      "independent_rehash": {
        "method": "independent sha256 recomputation of every approved migration",
        "all_hashes_match": true,
        "migrations_checked": 13
      },
      "drift": "none — no blocker"
    },
    {
      "step": 7,
      "name": "Negative controls — validator must fail on mutation",
      "status": "PASS",
      "evidence_class": "TEST-CONFIRMED",
      "method": "throwaway copies of plan/approved/validator; REPO_ROOT overrides; real files never mutated",
      "results": [
        {"control": "unmutated (control)", "exit_code": 0, "expected": 0, "verdict": "PASS"},
        {"control": "mutate a migration sha256", "exit_code": 8, "expected": 8, "verdict": "PASS"},
        {"control": "drop an entry from proposed set", "exit_code": 5, "expected": 5, "verdict": "PASS"},
        {"control": "reorder the set", "exit_code": 5, "expected": 5, "verdict": "PASS"}
      ]
    }
  ],

  "additional_local_checks": [
    {
      "name": "convergence guards fixture suite",
      "command": "bash scripts/test_convergence_guards.sh",
      "exit_code": 0,
      "result": "guards passed: 21 | failed: 0",
      "evidence_class": "TEST-CONFIRMED",
      "note": "no database, no network; 21 controlled failure modes including JSON parse failure, empty set, duplicates, unapproved entry, sha256 change, path traversal, apply-script guard rails, planner refusals"
    },
    {
      "name": "shadowed table definitions (ratchet)",
      "command": "python3 scripts/check_shadowed_table_definitions.py",
      "exit_code": 0,
      "result": "Tables declared more than once: 74 | Tables with shadowed columns: 0 | OK: no new shadowed table definitions.",
      "evidence_class": "SOURCE-CONFIRMED"
    },
    {
      "name": "shadowed repair coverage",
      "command": "python3 scripts/check_shadowed_repair_coverage.py",
      "exit_code": 0,
      "result": "PASS: committed repair coverage is intact (no baseline column removed); generator output 259 < committed 330 (BEHIND)",
      "evidence_class": "SOURCE-CONFIRMED"
    },
    {
      "name": "approved-snapshot match gate (the assertion the CI vitest spec runs)",
      "command": "python3 scripts/approve_convergence_plan.py --check",
      "exit_code": 0,
      "result": "approval matches the current plan",
      "evidence_class": "TEST-CONFIRMED"
    },
    {
      "name": "negative controls on the approved-snapshot gate (CI-run assertion)",
      "method": "throwaway copy of the script + plan + approved snapshot; migrations symlinked read-only; real files never mutated",
      "results": [
        {"control": "unmutated", "exit_code": 0, "verdict": "PASS"},
        {"control": "drop an entry from approved reviewed_apply_set", "exit_code": 1, "verdict": "PASS"},
        {"control": "mutate one migration sha256 in approved", "exit_code": 1, "verdict": "PASS"}
      ],
      "evidence_class": "TEST-CONFIRMED"
    }
  ],

  "ci_wiring_review": {
    "finding": "CORRECTED after direct verification. The convergence guards suite and the approved-snapshot match check ARE wired into CI. `scripts/test_convergence_guards.sh` is executed by the vitest spec `tests/frontend/lib/convergenceGuards.test.ts`, which vitest.config.ts includes (`tests/**/*.{test,spec}.{ts,tsx}`) and which `.github/workflows/ci.yml` runs via `npm run test:unit -- --coverage` in the `unit-tests` job. That same spec also runs `python3 scripts/approve_convergence_plan.py --check`, which fails (exit 1) if the approved snapshot's reviewed set or any migration sha256 moved — i.e. the scope/hash invariant is gated in CI.",
    "correction_of_prior_context": "An earlier read of this run characterised the validators as 'referenced only as paths: triggers, never executed'. That was WRONG: `scripts/validate_convergence_plan.py` and `scripts/apply_convergence_plan.sh` do appear only as `paths:` filters in `.github/workflows/schema-drift.yml`, but the guards suite and the snapshot check reach CI through the vitest unit-tests job, not through schema-drift.yml.",
    "residual_gaps": [
      "`scripts/validate_convergence_plan.py` is not invoked as a `run:` step anywhere; its scope/hash invariant is covered indirectly by `approve_convergence_plan.py --check` in the same vitest spec. The validator's own exit codes (5/8/10) are exercised only by the guards fixtures, not against the live plan in CI.",
      "`.github/workflows/schema-drift.yml` has no `convergence-plan-guards` job in this tree; the job named in issue #622 is introduced by PR #617 on `release/pre-ads-combined`, not present at this SHA.",
      "Branch coverage: the vitest `unit-tests` job and `schema-drift.yml` both trigger on `pull_request: branches: [main]`, so PRs based on `release/pre-ads-*` / `reconcile/pre-ads-*` are not gated by them — the concern of issue #622."
    ],
    "check_migration_apply_wiring": "`python3 scripts/check_migration_apply.py` runs in `.github/workflows/ci.yml` (line 244, `database-tests`) and in `schema-drift.yml`'s `migration-test` job, both against a postgres:15 service. Both are gated on runner allocation; per the inherited boundary runner_id=0 / zero steps is infrastructure-BLOCKED.",
    "consequence": "Absent a runner, nothing in CI executes. The only executable evidence available in this sandbox is the no-database guard/fixture set above, which reproduces the same assertions the vitest spec makes.",
    "action_taken": "No workflow change made; the branch-trigger question is issue #622 and is a release-process decision outside this run's authority.",
    "evidence_class": "SOURCE-CONFIRMED"
  },

  "blockers": [
    {
      "id": "B1",
      "description": "No database in sandbox — steps 1-3 (provision, apply chain, idempotency) and the DB level of steps 4-5 cannot run.",
      "classification": "BLOCKED (no database in sandbox)",
      "required_to_close": "a runner with PostgreSQL 15, or authorized CI execution of the database-tests job"
    },
    {
      "id": "B2",
      "description": "GitHub Actions cannot allocate runners on this account (runner_id=0, zero steps).",
      "classification": "INFRASTRUCTURE-BLOCKED",
      "required_to_close": "runner availability (not a billing/purchase action; owner decision)"
    },
    {
      "id": "B3",
      "description": "Branch coverage gap: the vitest unit-tests job and schema-drift.yml gate only `pull_request: branches: [main]`, so the convergence guards and the approved-snapshot check do not run on `release/pre-ads-*` / `reconcile/pre-ads-*` PRs (the subject of issue #622).",
      "classification": "UNRESOLVED",
      "required_to_close": "human review of the CI branch policy (issue #622); outside this run's authority"
    }
  ],

  "gate_verdict": {
    "scope_match": "PASS",
    "negative_controls": "PASS",
    "guards_suite": "PASS",
    "migration_chain_apply": "BLOCKED",
    "idempotency": "BLOCKED",
    "db_level_missing_object": "BLOCKED",
    "db_level_privileges": "BLOCKED",
    "overall": "NOT CERTIFIED — fail closed. Database-dependent steps are unexecuted verification gaps, never passes."
  },

  "evidence_classes": {
    "SOURCE-CONFIRMED": ["ci_wiring_review", "static prerequisites/privileges audit", "shadowed table definitions", "shadowed repair coverage"],
    "TEST-CONFIRMED": ["scope match", "negative controls", "guards suite 21/21", "missing-object detector fixture"],
    "BROWSER-CONFIRMED": [],
    "SECURITY-CONFIRMED": [],
    "INFERRED": ["chain would apply cleanly (NOT claimed as verified)"],
    "UNRESOLVED": ["migration chain apply", "idempotency replay", "DB-level missing-object rehearsal", "DB-level privileges"]
  },

  "safety": {
    "production_writes": false,
    "production_migrations_applied": false,
    "production_credentials_read": false,
    "secrets_logged": false,
    "migrations_edited": false,
    "approved_plan_edited": false
  }
}

```
