#!/usr/bin/env python3
"""Independent negative controls for scripts/validate_convergence_plan.py.

Runs entirely inside a disposable REPO_ROOT (copies of the plan, the approved
snapshot and the 13 reviewed migrations) so the real tree is never mutated.
A validator that passes every fixture is not a control, so the run is bracketed
by positive controls before and after the mutations.

Usage: python3 .artifacts/negative_controls.py
Exit: 0 when every fixture produced the expected exit code.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PLAN = REPO / "supabase/contract/convergence_plan.json"
APPROVED = REPO / "supabase/contract/convergence_plan.approved.json"
VALIDATOR = REPO / "scripts/validate_convergence_plan.py"
MIGRATIONS = REPO / "supabase/migrations"

# Expected exit codes, from the validator's documented contract.
CASES = [
    ("positive_control_before", None, 0),
    ("reorder_reviewed_set", "reorder", 5),
    ("drop_one_entry", "drop", 5),
    ("append_unapproved_entry", "append", 5),
    ("mutate_on_disk_migration", "mutate_migration", 8),
    ("delete_named_migration", "delete_migration", 7),
    ("mutate_approved_sha256", "mutate_approved_hash", 8),
    ("unparseable_plan", "unparseable", 2),
    ("no_reviewed_set", "no_set", 3),
    ("positive_control_after", None, 0),
]


def build_root(tmp: Path) -> tuple[Path, Path, Path]:
    root = tmp / "repo"
    (root / "supabase/contract").mkdir(parents=True)
    (root / "supabase/migrations").mkdir(parents=True)
    (root / "scripts").mkdir(parents=True)
    shutil.copy2(VALIDATOR, root / "scripts/validate_convergence_plan.py")
    plan = json.loads(PLAN.read_text())
    for name in plan["reviewed_apply_set"]:
        shutil.copy2(MIGRATIONS / name, root / "supabase/migrations" / name)
    shutil.copy2(PLAN, root / "supabase/contract/convergence_plan.json")
    shutil.copy2(APPROVED, root / "supabase/contract/convergence_plan.approved.json")
    return (
        root,
        root / "supabase/contract/convergence_plan.json",
        root / "supabase/contract/convergence_plan.approved.json",
    )


def apply_mutation(kind: str, root: Path, plan_path: Path, approved_path: Path) -> None:
    plan = json.loads(plan_path.read_text())
    approved = json.loads(approved_path.read_text())
    if kind == "reorder":
        plan["reviewed_apply_set"] = list(reversed(plan["reviewed_apply_set"]))
        plan_path.write_text(json.dumps(plan))
    elif kind == "drop":
        plan["reviewed_apply_set"] = plan["reviewed_apply_set"][:-1]
        plan_path.write_text(json.dumps(plan))
    elif kind == "append":
        plan["reviewed_apply_set"].append("20200101000000_unapproved.sql")
        plan_path.write_text(json.dumps(plan))
    elif kind == "mutate_migration":
        target = root / "supabase/migrations" / plan["reviewed_apply_set"][0]
        target.write_text(target.read_text() + "\n-- mutated after review\n")
    elif kind == "delete_migration":
        (root / "supabase/migrations" / plan["reviewed_apply_set"][0]).unlink()
    elif kind == "mutate_approved_hash":
        key = next(iter(approved["migration_sha256"]))
        approved["migration_sha256"][key] = "deadbeef" * 8
        approved_path.write_text(json.dumps(approved))
    elif kind == "unparseable":
        plan_path.write_text("{ this is not json")
    elif kind == "no_set":
        plan.pop("reviewed_apply_set", None)
        plan.pop("apply_set", None)
        plan_path.write_text(json.dumps(plan))
    else:
        raise SystemExit(f"unknown mutation {kind}")


def main() -> int:
    failures = 0
    with tempfile.TemporaryDirectory() as td:
        root, plan_path, approved_path = build_root(Path(td))
        pristine_plan = plan_path.read_text()
        pristine_approved = approved_path.read_text()
        for label, kind, expected in CASES:
            # Restore the disposable fixture before each case.
            plan_path.write_text(pristine_plan)
            approved_path.write_text(pristine_approved)
            shutil.rmtree(root / "supabase/migrations")
            (root / "supabase/migrations").mkdir()
            for name in json.loads(pristine_plan)["reviewed_apply_set"]:
                shutil.copy2(MIGRATIONS / name, root / "supabase/migrations" / name)
            if kind:
                apply_mutation(kind, root, plan_path, approved_path)
            proc = subprocess.run(
                [sys.executable, str(root / "scripts/validate_convergence_plan.py")],
                capture_output=True,
                text=True,
                env={**os.environ, "REPO_ROOT": str(root)},
            )
            ok = proc.returncode == expected
            failures += 0 if ok else 1
            print(
                f"{'ok  ' if ok else 'FAIL'} {label}: expected {expected}, got {proc.returncode}"
                f"{'' if ok else ' :: ' + (proc.stderr or proc.stdout).strip()[:200]}"
            )
    print(f"\nnegative controls: {len(CASES) - failures}/{len(CASES)} matched expectations")
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
