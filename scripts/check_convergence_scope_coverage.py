#!/usr/bin/env python3
"""Check that a proposed convergence plan represents one specific LIVE probe.

This is a read-only/offline scope gate, NOT an authorization to run migrations.
A clean result means plan/report alignment only; it does not prove that the
migrations can be applied, that objects will exist after replay, or that RLS,
ACLs, functions, data, triggers, Edge Functions or recovery are certified.

Examples:
    python3 scripts/check_convergence_scope_coverage.py \
        --verification /secure/live-verification.json \
        --plan /tmp/proposed-convergence-plan.json \
        --project-ref kgsgqvatyleetyquffya
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from urllib.parse import urlsplit


def _ident(obj: dict) -> tuple[str, str]:
    return (str(obj.get("kind", "")).lower(), str(obj.get("name", "")).lower())


def _report_objects(report: dict, key: str) -> list[dict]:
    value = report.get(key)
    if not isinstance(value, list):
        raise ValueError(f"live verification report missing array: {key}")
    if any(not isinstance(obj, dict) for obj in value):
        raise ValueError(f"live verification report contains non-object in {key}")
    return value


def assess(plan: dict, report: dict, project_ref: str) -> list[str]:
    problems: list[str] = []
    target = report.get("target", "")
    # A report from another project is a hard refusal, never best-effort.
    host = urlsplit(target).hostname if isinstance(target, str) else None
    if host != f"{project_ref}.supabase.co":
        problems.append(f"WRONG PROJECT: expected {project_ref}.supabase.co, report target={target!r}")

    try:
        missing = _report_objects(report, "missing")
        drift = _report_objects(report, "drift")
        unknown = _report_objects(report, "unknown")
    except ValueError as e:
        return problems + [str(e)]

    summary = report.get("summary")
    ps = plan.get("summary")
    items = plan.get("items")
    selected = plan.get("reviewed_apply_set")
    if not isinstance(summary, dict) or not isinstance(ps, dict):
        return problems + ["live report and plan must each have a summary object"]
    if not isinstance(items, list) or not isinstance(selected, list):
        return problems + ["plan requires explicit items[] and reviewed_apply_set[]"]
    if any(not isinstance(x, dict) for x in items) or any(not isinstance(x, str) for x in selected):
        return problems + ["plan items or selected migrations have invalid types"]
    if len(selected) != len(set(selected)):
        problems.append("reviewed_apply_set contains duplicate migration names")

    for report_key, objects in (("missing", missing), ("drift", drift), ("unknown", unknown)):
        measured = summary.get(report_key)
        if not isinstance(measured, int) or measured != len(objects):
            problems.append(
                f"LIVE REPORT INCONSISTENT: summary.{report_key}={measured!r}, "
                f"array has {len(objects)}"
            )

    # The REST probe cannot certify what it cannot reach. Never call the
    # resulting plan complete while unknowns or missing Edge Functions remain.
    if unknown:
        problems.append(f"LIVE SCOPE NOT CLASSIFIED: {len(unknown)} unreachable objects")
    edge_missing = summary.get("edge_functions_missing")
    if not isinstance(edge_missing, list):
        problems.append("live report lacks edge_functions_missing list")
    elif edge_missing:
        problems.append(f"EDGE FUNCTIONS NOT DEPLOYED: {len(edge_missing)} missing")

    declared_missing = {_ident(x) for x in missing}
    declared_drift = {_ident(x) for x in drift}
    mapped_missing = {_ident(x) for x in items if x.get("issue") == "MISSING_OBJECT"}
    mapped_drift = {_ident(x) for x in items if x.get("issue") == "SIGNATURE_DRIFT"}
    for label, actual, mapped in (
        ("MISSING_OBJECT", declared_missing, mapped_missing),
        ("SIGNATURE_DRIFT", declared_drift, mapped_drift),
    ):
        unplanned = actual - mapped
        obsolete = mapped - actual
        if unplanned:
            problems.append(f"{label}: {len(unplanned)} live objects not in plan: {sorted(unplanned)[:8]}")
        if obsolete:
            problems.append(f"{label}: {len(obsolete)} plan items not in live report: {sorted(obsolete)[:8]}")

    if len(declared_missing) != len(missing):
        problems.append("duplicate or name-colliding missing objects in live report")
    if len(declared_drift) != len(drift):
        problems.append("duplicate or name-colliding signature drift in live report")
    for name, expected in (
        ("missing_objects", len(missing)),
        ("signature_drift", len(drift)),
        ("reviewed_apply_migrations", len(selected)),
    ):
        if ps.get(name) != expected:
            problems.append(f"PLAN SUMMARY STALE: {name}={ps.get(name)!r}, expected {expected}")

    # Per-item provenance is required, but a canonical definer may be replaced
    # by an *approved* forward-repair migration. That equivalence requires a
    # separate signed review and cannot be inferred from filename equality.
    for x in items:
        if x.get("issue") not in ("MISSING_OBJECT", "SIGNATURE_DRIFT"):
            continue
        if not isinstance(x.get("defined_in"), str) or not x["defined_in"]:
            problems.append(f"UNMAPPED DEFINITION: {_ident(x)} has no defined_in")
    return problems


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--verification", required=True, type=Path)
    p.add_argument("--plan", required=True, type=Path)
    p.add_argument("--project-ref", required=True)
    args = p.parse_args()
    try:
        report = json.loads(args.verification.read_text(encoding="utf-8"))
        plan = json.loads(args.plan.read_text(encoding="utf-8"))
        if not isinstance(report, dict) or not isinstance(plan, dict):
            raise ValueError("inputs must be JSON objects")
        problems = assess(plan, report, args.project_ref)
    except (OSError, ValueError, json.JSONDecodeError) as e:
        print(f"FAIL: unable to evaluate verified live scope: {e}", file=sys.stderr)
        return 2
    if problems:
        print("BLOCKED: live convergence scope does not match the proposal")
        for issue in problems:
            print(f"  - {issue}")
        return 1
    print(
        "SCOPE ALIGNED ONLY (not migration/recovery certification): "
        f"{len(report['missing'])} missing objects, "
        f"{len(report['drift'])} signature drifts, "
        f"{len(plan['reviewed_apply_set'])} candidate migrations"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
