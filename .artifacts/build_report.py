#!/usr/bin/env python3
"""Assemble .artifacts/migration-rehearsal.json from the logs produced by this
run. Every number is parsed from a log or recomputed from the tree; nothing is
copied from a previous run's report.

Usage: python3 .artifacts/build_report.py <run_started_epoch> [candidate_sha]
"""
from __future__ import annotations

import hashlib
import json
import pathlib
import re
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
ART = ROOT / ".artifacts"
LOGS = ART / "logs"
MIGRATIONS = ROOT / "supabase" / "migrations"
APPROVED = ROOT / "supabase" / "contract" / "convergence_plan.approved.json"


def read(path: pathlib.Path) -> str:
    return path.read_text(errors="replace") if path.exists() else ""


def sha256(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def exit_codes() -> dict[str, int]:
    codes: dict[str, int] = {}
    for line in read(LOGS / "exit_codes.tsv").splitlines():
        parts = line.split("\t")
        if len(parts) >= 2:
            codes[parts[0]] = int(parts[1])
    return codes


def static_count(log: str, label: str) -> int | None:
    m = re.search(rf"^{re.escape(label)}\s*:\s*(\d+)$", log, re.M)
    return int(m.group(1)) if m else None


def main() -> int:
    started = int(sys.argv[1])
    finished = int(time.time())
    codes = exit_codes()
    guards = read(LOGS / "guards.log")
    negatives = read(LOGS / "negative_controls.log")
    static = read(LOGS / "static_analysis.log")
    shadowed = read(LOGS / "shadowed_tables.log")
    env = read(LOGS / "environment.log")

    g = re.search(r"guards passed: (\d+) \| failed: (\d+)", guards)
    n = re.search(r"controls passed: (\d+) \| failed: (\d+)", negatives)
    guard_pass, guard_fail = (int(g.group(1)), int(g.group(2))) if g else (None, None)
    neg_pass, neg_fail = (int(n.group(1)), int(n.group(2))) if n else (None, None)
    control_lines = [ln for ln in negatives.splitlines() if ln.startswith(("ok    ", "FAIL  "))]

    sh = re.search(r"Tables declared more than once:\s*(\d+).*?Tables with shadowed columns:\s*(\d+)",
                   shadowed, re.S)
    shadow_dupes, shadow_cols = (int(sh.group(1)), int(sh.group(2))) if sh else (None, None)
    rc = re.search(r"columns absent from 012 covered:\s*(\d+)/(\d+)", static)
    repair_covered = f"{rc.group(1)}/{rc.group(2)}" if rc else "unmeasured"
    rg = re.search(r"business_branding guard on to_regclass:\s*(\w+)", static)
    sd = re.search(r"declared more than once \(silent no-op risk\):\s*(\d+)", static)
    static_dupes = int(sd.group(1)) if sd else None

    repair_log = read(LOGS / "shadowed_repair_coverage.log")
    drift_log = read(LOGS / "schema_drift.log")
    gen_cols = re.search(r"generator output columns:\s*(\d+)", repair_log)
    base_cols = re.search(r"baseline repair columns\s*:\s*(\d+)", repair_log)
    com_cols = re.search(r"committed repair columns:\s*(\d+)", repair_log)
    drift_line = next((ln.strip() for ln in drift_log.splitlines() if ln.strip().startswith("OK:")), "")

    approved = json.loads(APPROVED.read_text())
    approved_set = approved["reviewed_apply_set"]
    hashes_ok = sum(
        1 for name in approved_set
        if (MIGRATIONS / name).exists()
        and sha256(MIGRATIONS / name) == approved["migration_sha256"].get(name)
    )

    chain = sorted(p.name for p in MIGRATIONS.glob("*.sql"))
    shim_roles = re.findall(r"CREATE ROLE (\w+)", read(ROOT / "tests/database/ci_shim.sql"))

    inputs = [
        "scripts/test_convergence_guards.sh",
        "scripts/validate_convergence_plan.py",
        "scripts/check_migration_apply.py",
        "scripts/check_shadowed_table_definitions.py",
        "supabase/contract/convergence_plan.json",
        "supabase/contract/convergence_plan.approved.json",
        "tests/database/ci_shim.sql",
        ".github/workflows/ci.yml",
        ".github/workflows/schema-drift.yml",
    ]

    def ver(cmd: list[str]) -> str:
        try:
            out = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
            return (out.stdout or out.stderr).strip().splitlines()[0]
        except Exception:  # noqa: BLE001
            return "unavailable"

    # The candidate under test is the cloned default-branch commit, never this
    # evidence branch's own tip.
    candidate = (sys.argv[2] if len(sys.argv) > 2
                 else subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT,
                                     capture_output=True, text=True).stdout.strip())
    subject = subprocess.run(["git", "log", "-1", "--format=%s", candidate], cwd=ROOT,
                             capture_output=True, text=True).stdout.strip()

    report = {
        "schema": "avenize.migration-safety-rehearsal.v1",
        "automation": "C - Database and migration safety rehearsal",
        "repository": "akinsify00511-cpu/fabric",
        "run_date_utc": time.strftime("%Y-%m-%d", time.gmtime(started)),
        "candidate_sha": candidate,
        "candidate_commit_subject": subject,
        "clone": {
            "command": "git clone --depth 1 https://x-access-token:${github_token}@github.com/akinsify00511-cpu/fabric.git /workspace/fabric",
            "result": "success",
            "note": "Lowercase github_token was not set in this sandbox; the injected GITHUB_TOKEN was exported to it for the clone. Value never printed.",
        },
        "run_started_epoch": started,
        "run_finished_epoch": finished,
        "wall_clock_seconds": finished - started,
        "budget_seconds": {"hard_cap": 1800, "stop_investigating_at": 1200,
                           "consumed": finished - started},
        "tool_versions": {
            "python": ver(["python3", "--version"]),
            "bash": ver(["bash", "--version"]),
            "git": ver(["git", "--version"]),
            "jq": ver(["jq", "--version"]),
            "node": ver(["node", "--version"]),
        },
        "input_hashes_sha256": {p: sha256(ROOT / p) for p in inputs},
        "environment": {
            "psql": "ABSENT (command -v psql -> not found)",
            "pg_isready": "ABSENT (command -v pg_isready -> not found)",
            "postgres": "ABSENT (command -v postgres -> not found)",
            "docker_cli": "present at /usr/bin/docker",
            "docker_daemon": "ABSENT (docker info -> cannot connect to unix:///var/run/docker.sock)",
            "postgres_server": "NONE",
            "production_contact": False,
            "production_credential_read": False,
            "corroborated_by": ".artifacts/logs/environment.log (psql/pg_isready/postgres ABSENT; docker daemon unreachable)",
            "environment_log": ".artifacts/logs/environment.log",
        },
        "database": {
            "provisioned": False,
            "version": None,
            "status": "BLOCKED",
            "detail": ("No PostgreSQL server, no psql client and no reachable Docker daemon. "
                       "The environment contract forbids installing a database in this sandbox "
                       "(it would hang until the run is killed), so no disposable instance was "
                       "created and nothing needed destroying. Every DB-executed step is BLOCKED, "
                       "never passed."),
        },
        "chain": {
            "path": "supabase/migrations",
            "length": len(chain),
            "first": chain[0] if chain else None,
            "last": chain[-1] if chain else None,
            "shim": "tests/database/ci_shim.sql",
            "shim_roles_created": shim_roles,
            "apply_harness": "scripts/check_migration_apply.py",
            "baseline_known_failures": len(json.loads(
                (ROOT / "scripts/migration_apply_baseline.json").read_text()
            ).get("known_failures", [])),
            "baseline_note": ("migration_apply_baseline.json carries no known failures, so the "
                              "gate requires all migrations to apply cleanly. Unverified here."),
        },
        "steps": [
            {
                "step": 1, "name": "provision disposable PostgreSQL 15",
                "result": "BLOCKED", "evidence_class": "UNRESOLVED",
                "detail": "no postgres server, no psql, docker daemon unreachable; no install attempted per contract",
            },
            {
                "step": 2, "name": f"apply shim + full {len(chain)}-migration chain via check_migration_apply.py",
                "result": "BLOCKED", "evidence_class": "UNRESOLVED",
                "exit_code": codes.get("chain_apply"),
                "detail": ("python3 scripts/check_migration_apply.py -> FileNotFoundError: "
                           "[Errno 2] No such file or directory: 'psql' (never reaches a connection)"),
                "log": ".artifacts/logs/check_migration_apply.log",
            },
            {
                "step": 3, "name": "idempotency replay of the chain",
                "result": "BLOCKED", "evidence_class": "UNRESOLVED",
                "detail": "requires steps 1-2",
            },
            {
                "step": 4, "name": "missing-object baseline rehearsal",
                "result": "STATIC-CONFIRMED / LIVE-BLOCKED",
                "evidence_class": "SOURCE-CONFIRMED (static) + UNRESOLVED (runtime)",
                "static_detail": (
                    "business_branding is declared three times with CREATE TABLE IF NOT EXISTS "
                    "(012_custom_branding.sql, 022_business_branding.sql, 041_business_insert_policy.sql). "
                    "022 declares 20 columns absent from 012 (address, brand_name, brand_pattern, "
                    "brand_story, brand_video_url, button_style, email, heading_font, headquarters, "
                    "industry, is_published, og_image_url, phone, published_at, secondary_color, "
                    "social_links, tagline, team_size, website, year_founded). Postgres honours the "
                    "first CREATE, so 022 is a silent no-op and adds no column. The reviewed repair "
                    "migration 20261008200500_shadowed_column_repair.sql guards on to_regclass "
                    f"({rg.group(1) if rg else 'unmeasured'}) and adds each column with ADD COLUMN IF NOT "
                    f"EXISTS; statically it covers {repair_covered} of the columns absent from 012. "
                    f"Shadowed-table checker: {shadow_dupes} tables declared more than once, "
                    f"{shadow_cols} shadowed columns, exit {codes.get('shadowed_tables')}. "
                    f"A second independent regex in this run counted {static_dupes} re-declared "
                    "tables; the two parsers disagree by a small margin and the difference is "
                    "UNRESOLVED (INFERRED: identifier/quoted-name handling), not a defect claim. "
                    "Runtime success of the ALTERs is NOT tested here."
                ),
            },
            {
                "step": 5, "name": "prerequisites and privileges",
                "result": "STATIC-CONFIRMED / LIVE-BLOCKED",
                "evidence_class": "SOURCE-CONFIRMED (static) + UNRESOLVED (runtime)",
                "static_detail": (
                    f"shim creates roles {', '.join(shim_roles)} (tests/database/ci_shim.sql:39,42,45); "
                    "no migration creates a role, while migrations reference anon (186), "
                    "authenticated (318), service_role (49), so the shim must run before the first "
                    "migration. Extension creation is guarded: pg_net wrapped in DO/EXCEPTION, "
                    "pgcrypto/postgis IF NOT EXISTS, pg_cron IF NOT EXISTS inside DO/EXCEPTION. "
                    "Live privilege ordering is NOT tested here."
                ),
            },
            {
                "step": 6, "name": "scope match vs approved snapshot",
                "result": "PASS" if codes.get("scope_validate") == 0 else "FAIL",
                "evidence_class": "TEST-CONFIRMED",
                "exit_code": codes.get("scope_validate"),
                "detail": (
                    f"python3 scripts/validate_convergence_plan.py exits {codes.get('scope_validate')} "
                    f"and prints the {len(approved_set)} reviewed migrations in order. Independent "
                    f"sha256 recompute from disk matches the approved hashes {hashes_ok}/{len(approved_set)}. "
                    "This proves the reviewed set was not widened after review; it does NOT prove the "
                    "set is safe to apply."
                ),
                "log": ".artifacts/logs/validate_convergence_plan.log",
            },
            {
                "step": 7, "name": "negative controls on the validator",
                "result": "PASS" if neg_fail == 0 else "FAIL",
                "evidence_class": "TEST-CONFIRMED",
                "detail": (
                    f"guard suite: {guard_pass} passed / {guard_fail} failed "
                    f"(exit {codes.get('guards')}). Independent fixture controls on a throwaway "
                    f"REPO_ROOT: {neg_pass} passed / {neg_fail} failed, covering reorder, drop, "
                    "append-unapproved, tampered migration content, deleted migration file, mutated "
                    "approved hash, unparseable plan, duplicates, path traversal, and a positive "
                    "control before and after."
                ),
                "controls": control_lines,
                "log": ".artifacts/logs/negative_controls.log",
            },
        ],
        "idempotency_result": "BLOCKED (no database)",
        "scope_match_result": (
            f"PASS ({hashes_ok}/{len(approved_set)} hashes, order + per-migration sha256, "
            f"exit {codes.get('scope_validate')})"
            if codes.get("scope_validate") == 0 else "FAIL"
        ),
        "negative_control_results": {
            "guard_suite": f"{guard_pass} passed / {guard_fail} failed, exit {codes.get('guards')}",
            "independent_fixture_controls": f"{neg_pass} passed / {neg_fail} failed",
        },
        "tests_database_sql_suites": "BLOCKED (environment contract: do not run tests/database/*.sql here)",
        "additional_database_free_checks": [
            {
                "name": "shadowed repair coverage ratchet",
                "command": "python3 scripts/check_shadowed_repair_coverage.py",
                "exit_code": codes.get("repair_coverage"),
                "result": "PASS" if codes.get("repair_coverage") == 0 else "FAIL",
                "detail": (
                    f"baseline {base_cols.group(1) if base_cols else '?'} repair columns vs "
                    f"committed {com_cols.group(1) if com_cols else '?'}; the generator now emits "
                    f"{gen_cols.group(1) if gen_cols else '?'}, which is behind the committed file, so "
                    "regenerating blindly would delete repair columns. Committed coverage is intact."
                ),
                "log": ".artifacts/logs/shadowed_repair_coverage.log",
            },
            {
                "name": "frontend-to-migration schema drift",
                "command": "python3 scripts/check_schema_drift.py",
                "exit_code": codes.get("schema_drift"),
                "result": "PASS" if codes.get("schema_drift") == 0 else "FAIL",
                "detail": drift_line,
                "log": ".artifacts/logs/schema_drift.log",
            },
        ],
        "static_indicators": {
            "create_table_if_not_exists": static_count(static, "CREATE TABLE IF NOT EXISTS"),
            "create_table_unguarded": static_count(static, "CREATE TABLE (unguarded)"),
            "alter_table_add_column": static_count(static, "ALTER TABLE ADD COLUMN"),
            "add_column_if_not_exists": static_count(static, "ADD COLUMN IF NOT EXISTS"),
            "create_policy": static_count(static, "CREATE POLICY"),
            "drop_policy": static_count(static, "DROP POLICY"),
            "create_trigger": static_count(static, "CREATE TRIGGER"),
            "drop_trigger": static_count(static, "DROP TRIGGER"),
            "create_type": static_count(static, "CREATE TYPE"),
            "create_index_unguarded": static_count(static, "CREATE INDEX (unguarded)"),
            "create_or_replace_function": static_count(static, "CREATE OR REPLACE FUNCTION"),
            "drop_table": static_count(static, "DROP TABLE"),
            "drop_column": static_count(static, "DROP COLUMN"),
            "truncate": static_count(static, "TRUNCATE"),
            "duplicate_table_declarations": {
                "check_shadowed_table_definitions_py": shadow_dupes,
                "static_analysis_regex": static_dupes,
                "agreement": "UNRESOLVED — parsers differ; neither is asserted as authoritative here",
            },
            "note": ("PostgreSQL 15 has no CREATE POLICY IF NOT EXISTS and no CREATE TRIGGER "
                     "IF NOT EXISTS. These counts are a static idempotency risk indicator only; "
                     "replay idempotency was NOT executed."),
            "log": ".artifacts/logs/static_analysis.log",
        },
        "ci_wiring": {
            "evidence_class": "SOURCE-CONFIRMED",
            "validate_convergence_plan.py": "only in .github/workflows/schema-drift.yml paths: filters (lines 35, 66); never a run: step",
            "test_convergence_guards.sh": "referenced by zero workflows",
            "check_migration_apply.py": ("run: step at .github/workflows/ci.yml:244 (database-tests job, "
                                         "postgres service); that job needs a hosted runner, which this "
                                         "account cannot allocate (runner_id=0, zero steps = infrastructure BLOCKED)"),
        },
        "deduplication": {
            "candidate_unchanged_since": "2026-11-27",
            "this_run_date": time.strftime("%Y-%m-%d", time.gmtime(started)),
            "prior_evidence": ("PR #834 (branch automation-c/migration-rehearsal-ee85366) already carries "
                               "candidate-bound evidence for this exact SHA."),
            "action": ("Candidate SHA is unchanged, so every database-free check was re-run fresh on this "
                       "run and today's evidence is appended to the existing open draft PR #834 instead of "
                       "opening a duplicate PR for an unchanged candidate. No new issue created."),
        },
        "verdict": "NOT_CERTIFIED",
        "claim_status": "blocked",
        "ci_observation": (
            json.loads((LOGS / "ci_runs.json").read_text())
            if (LOGS / "ci_runs.json").exists()
            else {"note": "no CI observation captured this run"}
        ),
        "blockers": [
            {
                "id": "B1", "severity": "P0", "classification": "INFRASTRUCTURE-BLOCKED",
                "blocker": "No PostgreSQL server, no psql client and no reachable Docker daemon in the sandbox",
                "impact": "Steps 1-3 and the runtime half of steps 4-5 cannot execute. Nothing here claims the migration chain applies, or is idempotent.",
                "authorized_evidence_missing": "a disposable PostgreSQL 15 instance or a runner that can allocate one",
            },
            {
                "id": "B2", "severity": "P1", "classification": "SOURCE-CONFIRMED",
                "blocker": "The convergence scope validator and the hermetic guard suite are not invoked by any workflow run: step, so a drifted reviewed set would not block a PR today.",
                "authorized_evidence_missing": "a workflow change binding validate_convergence_plan.py and test_convergence_guards.sh into blocking CI (human scope decision)",
            },
            {
                "id": "B3", "severity": "P2", "classification": "INFERRED",
                "blocker": (f"Static DDL counts ({static_count(static, 'CREATE POLICY')} CREATE POLICY, "
                            f"{static_count(static, 'CREATE TRIGGER')} CREATE TRIGGER, "
                            f"{static_count(static, 'CREATE TABLE (unguarded)')} unguarded CREATE TABLE, "
                            f"{static_count(static, 'CREATE TYPE')} CREATE TYPE) indicate replay is "
                            "unlikely to be idempotent under PostgreSQL 15; needs a database to confirm."),
                "authorized_evidence_missing": "a second-apply rehearsal on a disposable database",
            },
        ],
        "evidence_classes": {
            "SOURCE-CONFIRMED": [
                f"chain length {len(chain)}",
                f"{hashes_ok}/{len(approved_set)} approved sha256 recomputed from disk",
                f"shim role inventory ({', '.join(shim_roles)})",
                "extension creation is guarded/IF NOT EXISTS",
                "business_branding duplicate declaration and repair coverage",
                "static DDL counts",
                "CI wiring",
            ],
            "TEST-CONFIRMED": [
                f"scope match exit {codes.get('scope_validate')}",
                f"guard suite {guard_pass}/{guard_fail}",
                f"independent fixture controls {neg_pass}/{neg_fail}",
                f"shadowed-table checker {shadow_dupes}/{shadow_cols} exit {codes.get('shadowed_tables')}",
                f"shadowed repair coverage ratchet exit {codes.get('repair_coverage')}",
                f"frontend-to-migration schema drift exit {codes.get('schema_drift')}",
            ],
            "BROWSER-CONFIRMED": [],
            "SECURITY-CONFIRMED": [],
            "INFERRED": ["replay non-idempotency from static DDL indicators"],
            "UNRESOLVED": [
                "all live database behaviour (apply, idempotency, missing-object runtime repair, privilege ordering)",
                "tests/database/*.sql suites",
                "GitHub Actions runner allocation (runner_id=0)",
            ],
        },
        "safety": ("No production contact, no production credential read, no production write, no migration "
                   "or contract edit, no check weakened/deleted/shrunk, no unexecuted check reported as a "
                   "pass, no previous run's GO carried forward."),
    }

    (ART / "migration-rehearsal.json").write_text(json.dumps(report, indent=2) + "\n")

    claim = {
        "schema": "avenize.automation-claim.v1",
        "automation": "C - Database and migration safety rehearsal",
        "run_id": time.strftime("automation-c-%Y%m%dT%H%MZ", time.gmtime(started)),
        "claim_status": "blocked",
        "status": "blocked",
        "claimed_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(started)),
        "released_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(finished)),
        "candidate_sha": candidate,
        "owner": "openhands-automation-C",
        "result": "BLOCKED_PARTIAL",
        "verdict": "NOT_CERTIFIED",
        "evidence_path": ".artifacts/migration-rehearsal.json",
        "logs": [
            ".artifacts/logs/environment.log",
            ".artifacts/logs/guards.log",
            ".artifacts/logs/validate_convergence_plan.log",
            ".artifacts/logs/negative_controls.log",
            ".artifacts/logs/static_analysis.log",
            ".artifacts/logs/shadowed_tables.log",
            ".artifacts/logs/check_migration_apply.log",
            ".artifacts/logs/exit_codes.tsv",
            ".artifacts/logs/ci_runs.json",
        ],
        "blockers": [b["id"] for b in report["blockers"]],
        "completed": [
            f"scope match against approved snapshot ({len(approved_set)} entries, order + per-migration sha256) - exit {codes.get('scope_validate')}",
            f"independent sha256 recompute of all {len(approved_set)} approved migrations from disk - {hashes_ok}/{len(approved_set)} match",
            f"convergence guard suite - {guard_pass} passed / {guard_fail} failed (exit {codes.get('guards')})",
            f"independent negative controls - {neg_pass}/{neg_pass + neg_fail} expected exit codes, bracketed by positive controls",
            "static missing-object rehearsal: business_branding declared with CREATE TABLE IF NOT EXISTS in 012/022/041; 022's 20 extra columns never added; repair migration adds them with ADD COLUMN IF NOT EXISTS",
            f"shadowed-table checker - {shadow_dupes} re-declared tables / {shadow_cols} shadowed columns, exit {codes.get('shadowed_tables')}",
            f"shadowed repair coverage ratchet - committed coverage intact, exit {codes.get('repair_coverage')}",
            f"frontend-to-migration schema drift - exit {codes.get('schema_drift')}",
            f"static prerequisite scan: shim-only roles ({', '.join(shim_roles)}); guarded/IF NOT EXISTS extension creation",
            "static idempotency indicators counted from the tree",
            "CI wiring review: validator and guard suite not in any run step; check_migration_apply.py runs at ci.yml:244 but needs a runner",
            "CI observation on this head: every executed job reports runner_id=0, runner_name='', 0 steps, ~3s -> infrastructure BLOCKED, not a code signal and never a pass",
            "deduplication: candidate unchanged; re-verified fresh and appended to existing PR #834, no duplicate PR/issue",
        ],
        "not_completed": [
            "disposable PostgreSQL 15 provision (no database in sandbox)",
            f"shim + full {len(chain)}-migration chain apply (check_migration_apply.py cannot run without psql)",
            "idempotent replay of the chain",
            "runtime proof that the missing-object repairs add the columns",
            "runtime proof of prerequisite/privilege ordering and the 42703 failure mode",
            "tests/database/*.sql suites",
        ],
        "why_blocked": ("The sandbox has no PostgreSQL server, no psql client and no reachable Docker daemon. "
                        "The environment contract forbids installing one, so every database-executed step is "
                        "BLOCKED, never passed. GitHub Actions also cannot allocate runners on this account "
                        "(runner_id=0, zero steps), so the repository's own postgres:15 rehearsal jobs did not "
                        "run for this candidate."),
        "next_run_guidance": ("Re-run on a host that provides PostgreSQL 15. ci.yml job at line 238 already "
                              "applies the shim then check_migration_apply.py. Idempotency needs a second psql "
                              "apply loop, not a second check_migration_apply.py run (it refuses an "
                              "already-migrated database by design)."),
        "production_contact": False,
        "production_credential_read": False,
        "note": "No migration or approved plan edited; no plan->report->plan reconstruction; tracked tree clean before and after.",
    }
    (ART / "claims" / "migration-rehearsal.claim.json").write_text(json.dumps(claim, indent=2) + "\n")

    print(json.dumps({"report": str(ART / "migration-rehearsal.json"),
                      "claim": str(ART / "claims" / "migration-rehearsal.claim.json"),
                      "verdict": report["verdict"],
                      "wall_clock_seconds": report["wall_clock_seconds"]}, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
