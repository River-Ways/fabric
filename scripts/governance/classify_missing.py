#!/usr/bin/env python3
"""Classify production-missing contract objects without inventing dependencies.

The ordering in production_plan.json is a prioritisation heuristic only.
It is NOT a topological dependency order and MUST NOT be used as an
executable migration plan. Missing objects require dependency and security
review before any migration is authored or applied.
"""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
REPORT_PATH = ROOT / "supabase" / "contract" / "verification_report.json"
INTERNAL_AB = ROOT / "governance" / "intentionally-absent.json"
PLAN_PATH = ROOT / "governance" / "production_plan.json"

CONTRACTS = json.loads((ROOT / "supabase" / "contract" / "production_contract.json").read_text())
VERIF = json.loads(REPORT_PATH.read_text())


def classify() -> dict:
    report = (VERIF or {}).get("missing", []) or []
    objects = []
    for rec in report:
        name = rec.get("name") or rec.get("object_name")
        kind = rec.get("kind") or rec.get("object_type")
        candidates = [c for c in CONTRACTS["objects"] if c.get("name") == name and c.get("kind") == kind]
        entry = candidates[0] if candidates else {}
        objects.append({
            "name": name,
            "kind": kind,
            "defined_in": entry.get("defined_in") or rec.get("defined_in"),
            "frontend_referenced": entry.get("frontend_referenced", False),
            "security_sensitive": entry.get("security_sensitive", False),
            "repairable": entry.get("repairable", False),
            "signatures": entry.get("signatures"),
        })
    return {"objects": objects}


def prioritize_missing_objects(objects) -> list:
    """Prioritise user-surface objects; this does not infer dependencies."""
    ordered = sorted(
        objects,
        key=lambda obj: (
            0 if obj.get("frontend_referenced", False) else 1,
            obj["name"],
        ),
    )
    return [{"order": i + 1, **obj} for i, obj in enumerate(ordered)]


def main() -> int:
    objects = classify()["objects"]
    plan = prioritize_missing_objects(objects)
    genuine_production = [obj for obj in plan if not obj["security_sensitive"]]
    security_sensitive_production = [obj for obj in plan if obj["security_sensitive"]]
    PLAN_PATH.write_text(json.dumps({
        "total": len(plan),
        "ordering_basis": "frontend_reference_priority_only",
        "executable": False,
        "genuine_production": genuine_production,
        "security_sensitive_production": security_sensitive_production,
        "intentional_absent": [],
        "renamed_replaced": [],
        "dependency_bound": [],
    }, indent=2) + "\n")
    INTERNAL_AB.write_text(json.dumps({
        "names": [],
        "explanation": "No intentionally-absent objects registered. Security-sensitive objects stay production-required and must be dealt with via RLS gates and not treated as wallpaper.",
    }, indent=2) + "\n")
    print(f"objects classified: {len(plan)}")
    print(json.dumps({
        "genuine_production": len(genuine_production),
        "security_sensitive_production": len(security_sensitive_production),
        "intentional_absent": 0,
        "renamed_replaced": 0,
        "dependency_bound": 0,
        "executable": False,
    }, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
