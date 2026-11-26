#!/usr/bin/env python3
"""approve_convergence_plan.py — pin the CURRENT reviewed set as the approved
snapshot, with a sha256 per migration.

Run this only AFTER reviewing `supabase/contract/convergence_plan.json`. From
then on, `validate_convergence_plan.py` refuses to apply anything that differs
from the snapshot, so the reviewed set cannot silently change.

    python3 scripts/approve_convergence_plan.py            # write the snapshot
    python3 scripts/approve_convergence_plan.py --check    # verify only
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

from convergence_provenance import ProvenanceError, source_report_hashes

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
PLAN = ROOT / "supabase" / "contract" / "convergence_plan.json"
APPROVED = ROOT / "supabase" / "contract" / "convergence_plan.approved.json"


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def build() -> dict:
    plan = json.loads(PLAN.read_text())
    reviewed = plan["reviewed_apply_set"]
    hashes: dict[str, str] = {}
    missing: list[str] = []
    for m in reviewed:
        p = MIGRATIONS / m
        if p.exists():
            hashes[m] = sha256(p)
        else:
            missing.append(m)
    if missing:
        raise SystemExit(f"ERROR: reviewed set names migrations not in the tree: {missing}")
    generated_from = plan.get("generated_from", {})
    try:
        report_hashes, _reports = source_report_hashes(generated_from, ROOT)
    except ProvenanceError as exc:
        raise SystemExit(f"ERROR: refusing approval without complete live-probe provenance: {exc}") from exc
    return {
        "reviewed_apply_set": reviewed,
        "migration_sha256": hashes,
        "generated_from": generated_from,
        "generated_from_sha256": report_hashes,
        "summary": plan.get("summary", {}),
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="verify the snapshot matches, do not write")
    args = ap.parse_args()

    snapshot = build()
    if args.check:
        if not APPROVED.exists():
            print("APPROVAL MISSING: run without --check to approve", file=sys.stderr)
            return 1
        current = json.loads(APPROVED.read_text())
        same = (current.get("reviewed_apply_set") == snapshot["reviewed_apply_set"]
                and current.get("migration_sha256") == snapshot["migration_sha256"]
                and current.get("generated_from") == snapshot["generated_from"]\n                and current.get("generated_from_sha256") == snapshot["generated_from_sha256"])
        if not same:
            print("APPROVAL STALE: the reviewed set or a migration hash changed — re-review", file=sys.stderr)
            return 1
        print("approval matches the current plan")
        return 0

    APPROVED.write_text(json.dumps(snapshot, indent=2, sort_keys=True) + "\n")
    print(f"approved {len(snapshot['reviewed_apply_set'])} migrations -> {APPROVED.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
