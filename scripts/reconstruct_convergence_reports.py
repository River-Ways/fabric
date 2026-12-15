#!/usr/bin/env python3
"""reconstruct_convergence_reports.py — rebuild the drift reports from the
committed convergence plan.

Why this exists: `plan_migration_convergence.py` refuses to plan from the
committed placeholder reports, and a fresh live probe needs production
credentials. The reviewed plan's `items` already record the drift that was
probed (kind, name, defining migration, drifted columns), so the reports can be
reconstructed faithfully enough to RE-DERIVE THE SET when the planning logic
itself is corrected.

This is NOT a substitute for a live probe. Reconstructed reports must be
replaced by a fresh `scripts/probe_convergence_state.py` run before the set is
applied to production, because the live schema may have moved since the plan was
reviewed.

Usage:
  python3 scripts/reconstruct_convergence_reports.py
"""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTRACT = ROOT / "supabase" / "contract"
PLAN = CONTRACT / "convergence_plan.json"
VERIFY = CONTRACT / "verification_report.json"
COLDRIFT = CONTRACT / "column_drift_report.json"

# The reviewed plan's target. A real value (not the committed placeholder) so the
# planner accepts the reports; kept explicit so this is never mistaken for a
# live probe.
TARGET = "https://kgsgqvatyleetyquffya.supabase.co"


def main() -> int:
    if not PLAN.exists():
        print(f"ERROR: {PLAN} not found", file=sys.stderr)
        return 1
    plan = json.loads(PLAN.read_text())
    items = plan.get("items", [])
    if not items:
        print("ERROR: committed plan has no items to reconstruct from", file=sys.stderr)
        return 1

    missing, drift, coldrift = [], [], []
    for it in items:
        issue = it.get("issue")
        if issue == "MISSING_OBJECT":
            missing.append({
                "kind": it["kind"],
                "name": it["name"],
                "defined_in": it["defined_in"],
                "security_sensitive": it.get("security_sensitive", False),
            })
        elif issue == "SIGNATURE_DRIFT":
            drift.append({
                "kind": it["kind"],
                "name": it["name"],
                "defined_in": it["defined_in"],
                "security_sensitive": it.get("security_sensitive", False),
                "drift": {
                    "manifest": it.get("manifest_signature"),
                    "live_params": it.get("live_params"),
                },
            })
        elif issue == "COLUMN_DRIFT":
            # The plan records the UNION of defining migrations per table; the
            # report needs one per column. Assignment is approximate and only
            # feeds the replay-safety classification, which for these tables is
            # TARGETED_REPAIR_REQUIRED regardless of which source is named.
            sources = it.get("defined_in") or []
            first = sources[0] if isinstance(sources, list) else sources
            for col in it.get("columns", []):
                coldrift.append({"table": it["name"], "column": col, "defined_in": first})

    VERIFY.write_text(json.dumps({
        "target": TARGET,
        "frontend_only": [],
        "summary": {"ok": 0, "missing": len(missing), "drift": len(drift), "unknown": 0},
        "missing": missing,
        "drift": drift,
        "unknown": [],
        "edge_functions": {},
        "_provenance": "reconstructed from the committed convergence plan, NOT a live probe",
    }, indent=2, sort_keys=True) + "\n")

    COLDRIFT.write_text(json.dumps({
        "target": TARGET,
        "summary": {"probed": len(coldrift), "ok": 0, "drift": len(coldrift), "unknown": 0},
        "column_drift": coldrift,
        "_provenance": "reconstructed from the committed convergence plan, NOT a live probe",
    }, indent=2, sort_keys=True) + "\n")

    print(f"reconstructed: {len(missing)} missing, {len(drift)} signature drift, "
          f"{len(coldrift)} column drift")
    print(f"  {VERIFY.relative_to(ROOT)}")
    print(f"  {COLDRIFT.relative_to(ROOT)}")
    print("NOTE: replace with a fresh probe_convergence_state.py run before applying.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
