#!/usr/bin/env python3
"""approve_convergence_plan.py - pin the reviewed set, bound to exact inputs.

Run this only AFTER reviewing `supabase/contract/convergence_plan.json`. From
then on `validate_convergence_plan.py` refuses to apply anything that differs
from the snapshot, so the reviewed set cannot silently change.

The snapshot is not just the set and a per-migration hash (issue #614). It also
binds the evidence that produced it: the probe artifact's SHA-256, the candidate
tree, the contract manifest and the six security-critical repairs. That way a
stale probe, a swapped project, a moved manifest or a dropped repair all fail
approval rather than passing on an unchanged-looking set.

    python3 scripts/approve_convergence_plan.py            # write the snapshot
    python3 scripts/approve_convergence_plan.py --check    # verify only
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

from provenance_artifacts import (  # noqa: E402
    APPROVED,
    PLAN,
    ProvenanceError,
    assert_candidate_in_history,
    assert_approval_current,
    build_approval,
    load_artifact,
)


def build() -> dict:
    """Build the approval record from the current plan and the committed evidence.

    Both the artifact and the plan are required. The artifact supplies the
    provenance binding; the plan supplies the reviewed set. Neither is inferred
    from the other.
    """
    if not PLAN.exists():
        raise ProvenanceError(12, f"{PLAN.relative_to(ROOT)} is missing - generate it first")
    artifact = load_artifact()
    # Approving a set whose evidence predates the candidate is the stale-evidence
    # failure this whole change exists to prevent, so it is never allowed here.
    assert_candidate_in_history(artifact)
    plan = json.loads(PLAN.read_text())
    return build_approval(plan, artifact)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="verify the snapshot matches, do not write")
    args = ap.parse_args()

    try:
        snapshot = build()
    except ProvenanceError as exc:
        print(f"REFUSED (provenance): {exc}", file=sys.stderr)
        return exc.code

    if args.check:
        if not APPROVED.exists():
            print("APPROVAL MISSING: run without --check to approve", file=sys.stderr)
            return 1
        current = json.loads(APPROVED.read_text())
        try:
            plan = json.loads(PLAN.read_text())
            artifact = load_artifact()
            assert_approval_current(current, plan, artifact)
        except ProvenanceError as exc:
            print(f"APPROVAL STALE: {exc}", file=sys.stderr)
            return 1
        print("approval matches the current plan and its bound inputs")
        return 0

    APPROVED.write_text(json.dumps(snapshot, indent=2, sort_keys=True) + "\n")
    print(
        f"approved {len(snapshot['reviewed_apply_set'])} migrations "
        f"-> {APPROVED.relative_to(ROOT)}"
    )
    print(f"  candidate      : {snapshot['candidate_sha'][:12]} (tree {snapshot['candidate_tree_sha'][:12]})")
    print(f"  probe artifact : {snapshot['probe_artifact_sha256'][:16]}...")
    print(f"  manifest       : {snapshot['contract_manifest_sha256'][:16]}...")
    return 0


if __name__ == "__main__":
    sys.exit(main())

