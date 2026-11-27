#!/usr/bin/env python3
"""Build a filename-ordered inventory of migrations referenced by the probe.

This is an inventory, not an executable migration plan. Filename order does
not prove object dependencies, safe replay, tenant isolation, or production
readiness. Review and rehearsal are required before any migration is applied.
"""
from __future__ import annotations

import json
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
PLAN_PATH = ROOT / "governance" / "ordered_migrations.json"
INTERNAL_AB = ROOT / "governance" / "intentionally-absent.json"
REPORT = ROOT / "supabase" / "contract" / "verification_report.json"


def parse_order(name: str):
    """Sort timestamped migration filenames first; sort legacy names last."""
    match = re.match(r"^(\d{14})_.*\.sql$", name)
    if match:
        return (0, int(match.group(1)), name)
    return (1, 0, name)


def main() -> int:
    verify = json.loads(REPORT.read_text())
    missing = verify["missing"]

    by_source = defaultdict(list)
    for obj in missing:
        src = obj.get("defined_in") or "0000_manual.sql"
        by_source[src].append(obj)

    ordered_sources = sorted(by_source, key=parse_order)
    plan = {
        "ordering_basis": "migration_filename_timestamp_only",
        "executable": False,
        "ordered_sources": ordered_sources,
        "missing_by_source": {
            src: [obj["name"] for obj in by_source[src]]
            for src in ordered_sources
        },
    }
    PLAN_PATH.write_text(json.dumps(plan, indent=2) + "\n")
    INTERNAL_AB.write_text(json.dumps({
        "names": [],
        "explanation": "No intentionally-absent objects are currently registered. The migration inventory is sorted by filename only; it is not dependency-ordered or approved for application.",
    }, indent=2) + "\n")
    print(f"Inventoried {len(ordered_sources)} migration sources for {len(missing)} missing objects; not an executable plan.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
