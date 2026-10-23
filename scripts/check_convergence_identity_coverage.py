#!/usr/bin/env python3
"""Prove migration identity coverage for confirmed MISSING objects, not UNKNOWNs.

Inputs are immutable external artifacts: an actual live verifier report, a
proposed plan, and a parser-produced migration-to-definition inventory. The
inventory is a claim to test/review, not execution of the migration or proof of
safe replay. Source hashes/creation SQL still need review separately.

Usage:
  python3 scripts/check_convergence_identity_coverage.py \
    --verification /secure/live-verification.json \
    --plan /tmp/convergence_proposal.json \
    --definitions /tmp/migration_definitions.json \
    --project-ref kgsgqvatyleetyquffya \
    --source-commit <exact full 40-char sha>
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

SAFE_KINDS = {"table", "view", "function"}
FULL_SHA = re.compile(r"^[0-9a-f]{40}$")
PROJECT_REF = "kgsgqvatyleetyquffya"


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def key(row: dict) -> tuple[str, str]:
    kind = str(row.get("kind", "")).lower()
    name = str(row.get("name", "")).lower()
    if kind not in SAFE_KINDS or not re.fullmatch(r"[a-z_][a-z_0-9]*", name):
        raise ValueError(f"bad kind/name identity: {kind!r} {name!r}")
    return kind, name


def validate(report: dict, plan: dict, definitions: dict, *,
             project_ref: str, source_commit: str,
             report_sha256: str, plan_sha256: str) -> tuple[list[str], dict]:
    errors: list[str] = []
    if project_ref != PROJECT_REF or not FULL_SHA.fullmatch(source_commit):
        return ["bad project or full source commit"], {}
    if not isinstance(definitions, dict) or definitions.get("project_ref") != project_ref:
        return ["definition inventory has wrong project"], {}
    if definitions.get("source_commit") != source_commit:
        errors.append("definition inventory source_commit differs from pinned source")
    if definitions.get("verification_sha256") != report_sha256:
        errors.append("definition inventory references another live verification file")
    if definitions.get("plan_sha256") != plan_sha256:
        errors.append("definition inventory references another proposed plan file")
    if not isinstance(report, dict) or not isinstance(plan, dict):
        return errors + ["plan and report must be JSON objects"], {}
    target = report.get("target", "")
    if not isinstance(target, str) or not re.fullmatch(
        r"https?://" + re.escape(project_ref) + r"\.supabase\.co/?", target
    ):
        errors.append("live verification target is not exact Avenize Supabase host")
    missing = report.get("missing")
    unknown = report.get("unknown")
    selected = plan.get("reviewed_apply_set")
    inventory = definitions.get("definitions")
    if not all(isinstance(x, list) for x in (missing, unknown, selected, inventory)):
        return errors + ["expected missing[], unknown[], reviewed_apply_set[], definitions[]"], {}
    if any(not isinstance(x, dict) for x in missing + unknown + inventory):
        return errors + ["malformed object identity in input"], {}
    if any(not isinstance(x, str) for x in selected):
        return errors + ["malformed migration list"], {}
    if len(selected) != len(set(selected)):
        errors.append("duplicate migration selected")
    if report.get("summary", {}).get("missing") != len(missing):
        errors.append("live missing summary differs from observed identity list")
    if report.get("summary", {}).get("unknown") != len(unknown):
        errors.append("live unknown summary differs from unknown identity list")
    if plan.get("summary", {}).get("reviewed_apply_migrations") != len(selected):
        errors.append("selected count differs from plan summary")
    try:
        required = [key(obj) for obj in missing]
        opaque = [key(obj) for obj in unknown if obj.get("kind") in SAFE_KINDS]
        index: dict[tuple[str, str], set[str]] = {}
        for item in inventory:
            identity = key(item)
            migration = item.get("migration")
            if not isinstance(migration, str) or not migration.endswith(".sql") or "/" in migration:
                errors.append(f"invalid migration origin for {identity!r}")
                continue
            index.setdefault(identity, set()).add(migration)
    except ValueError as e:
        return errors + [str(e)], {}
    if len(required) != len(set(required)):
        errors.append("duplicate missing-object identities")
    if set(required) & set(opaque):
        errors.append("objects simultaneously marked MISSING and UNREACHABLE")
    selected_names = set(selected)
    uncovered = [identity for identity in required if not (index.get(identity, set()) & selected_names)]
    covered = len(required) - len(uncovered)
    if uncovered:
        errors.append(f"IDENTITY COVERAGE FAILURE: {len(uncovered)} / {len(required)} confirmed missing objects are not defined by selected migrations")
        errors.append(f"sample uncovered: {uncovered[:12]}")
    return errors, {
        "confirmed_missing": len(required),
        "identity_covered": covered,
        "identity_uncovered": len(uncovered),
        "unreachable_not_counted_missing": len(unknown),
        "reviewed_migrations": len(selected),
    }


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--verification", type=Path, required=True)
    ap.add_argument("--plan", type=Path, required=True)
    ap.add_argument("--definitions", type=Path, required=True)
    ap.add_argument("--project-ref", required=True)
    ap.add_argument("--source-commit", required=True)
    args = ap.parse_args()
    try:
        report = json.loads(args.verification.read_text())
        plan = json.loads(args.plan.read_text())
        definitions = json.loads(args.definitions.read_text())
        problems, result = validate(
            report, plan, definitions,
            project_ref=args.project_ref, source_commit=args.source_commit,
            report_sha256=sha(args.verification), plan_sha256=sha(args.plan)
        )
    except (OSError, ValueError, json.JSONDecodeError) as e:
        print(f"BLOCKED: unavailable/malformed evidence: {e}", file=sys.stderr)
        return 2
    if result:
        print(json.dumps(result, sort_keys=True))
    for problem in problems:
        print(f"BLOCKED: {problem}", file=sys.stderr)
    if problems:
        return 1
    print("IDENTITY COVERAGE ONLY: all CONFIRMED missing names/types have source definitions in the proposal; replay safety and post-apply verification remain UNPROVEN")
    return 0


if __name__ == "__main__":
    sys.exit(main())
