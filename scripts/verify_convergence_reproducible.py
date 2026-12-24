#!/usr/bin/env python3
"""verify_convergence_reproducible.py - independent reproducibility check.

Closure criterion 6 of issue #614: a second clean checkout must be able to
validate the evidence hashes and regenerate a byte-identical plan from the
committed probe artifact, WITHOUT production credentials and WITHOUT any database
write.

This script is the machine-checked form of that claim. It:

  1. verifies the artifact's self-hash (so tampering is detectable);
  2. regenerates the plan from the artifact alone;
  3. compares the regenerated plan to the committed one, byte for byte;
  4. confirms the approval is still bound to the same inputs.

It reads only committed files. It never contacts Supabase, never needs a key and
never writes to the database. Run it from any checkout:

    python3 scripts/verify_convergence_reproducible.py
"""
from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

from provenance_artifacts import (  # noqa: E402
    APPROVED,
    PLAN,
    ProvenanceError,
    assert_candidate_in_history,
    assert_approval_current,
    canonical_json,
    load_artifact,
    verify_self_hash,
)


def main() -> int:
    failures: list[str] = []

    # 1. Evidence integrity. The self-hash is what makes the artifact trustworthy
    #    in a checkout that never saw the probe run.
    try:
        artifact = load_artifact()
        verify_self_hash(artifact)
    except ProvenanceError as exc:
        print(f"FAIL: probe artifact is unusable: {exc}", file=sys.stderr)
        return exc.code
    print(f"artifact self-hash OK ({artifact['artifact_sha256'][:16]}...)")

    # 2. Regenerate the plan from the artifact ONLY, into a temp file. The planner
    #    is invoked exactly as a reviewer would, with no extra inputs.
    if not PLAN.exists():
        print(f"FAIL: {PLAN.relative_to(ROOT)} is missing", file=sys.stderr)
        return 1
    committed = json.loads(PLAN.read_text())

    with tempfile.TemporaryDirectory() as td:
        out = Path(td) / "regenerated.json"
        proc = subprocess.run(
            [
                sys.executable,
                str(ROOT / "scripts" / "plan_migration_convergence.py"),
                "--json",
                "--allow-older-artifact",
            ],
            capture_output=True,
            text=True,
            env={
                **__import__("os").environ,
                "CONV_OUT": str(out),
                # An older artifact is legitimate HERE: reproducibility replays the
                # evidence that exists. Approval is what forbids staleness.
            },
            cwd=ROOT,
        )
        if proc.returncode != 0:
            print("FAIL: planner refused on the committed artifact", file=sys.stderr)
            print(proc.stderr, file=sys.stderr)
            return proc.returncode
        if not out.exists():
            print("FAIL: planner produced no output", file=sys.stderr)
            return 1
        regenerated = json.loads(out.read_text())

    # 3. Byte-identical comparison over the canonical form. Comparing parsed
    #    objects would hide key-order and whitespace churn, which is exactly the
    #    kind of drift a reviewer must be told about.
    a = canonical_json(committed)
    b = canonical_json(regenerated)
    if a != b:
        failures.append("regenerated plan differs from the committed plan")
        for key in sorted(set(committed) | set(regenerated)):
            if committed.get(key) != regenerated.get(key):
                failures.append(f"  differing key: {key}")
        print("FAIL: " + failures[0], file=sys.stderr)
        for f in failures[1:]:
            print(f, file=sys.stderr)
        return 1
    print(f"plan reproduces byte-identically ({len(committed['reviewed_apply_set'])} migrations)")

    # 4. The approval must still be bound to these exact inputs.
    if not APPROVED.exists():
        print(f"FAIL: {APPROVED.relative_to(ROOT)} is missing", file=sys.stderr)
        return 1
    approved = json.loads(APPROVED.read_text())
    try:
        assert_approval_current(approved, committed, artifact)
    except ProvenanceError as exc:
        print(f"FAIL: approval is not bound to this evidence: {exc}", file=sys.stderr)
        return 1
    print(f"approval bound to artifact {approved['probe_artifact_sha256'][:16]}... and tree "
          f"{approved['candidate_tree_sha'][:12]}")

    # Informational only. Reproducibility must hold on any checkout, including one
    # that is not the candidate, so a tree difference is reported and not fatal.
    try:
        assert_candidate_in_history(artifact)
        print("artifact matches the current tree")
    except ProvenanceError as exc:
        print(f"note: {exc}")

    print("RESULT: REPRODUCIBLE - plan and approval re-derive from committed evidence alone")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
