"""Shared fixture builder for convergence-provenance tests.

Before issue #614 the validator compared the reviewed set and per-migration
hashes only, so a test could write two small JSON files and exercise the
invariants. Approval is now bound to the evidence that produced the set, so a
fixture that expects validation to PASS must also supply a bound probe artifact.

This helper builds one that is genuinely bound - real candidate commit, real
contract manifest, self-hashed payload - so the fixtures stay honest. Tests that
assert a REFUSAL (bad summary, dropped repair, tampered hash) do not need it:
those guards fire before the provenance check.
"""
from __future__ import annotations

import hashlib
import json
import subprocess
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


def _git(*args: str) -> str:
    return subprocess.run(
        ["git", *args], cwd=REPO, capture_output=True, text=True, check=True
    ).stdout.strip()


def write_bound_artifact(dest: Path) -> str:
    """Write a self-hashed probe artifact bound to the current commit.

    Returns its artifact_sha256. The findings are empty because these fixtures
    test approval invariants, not plan derivation - the artifact exists to
    satisfy the binding, and its hash is what the approval pins.
    """
    import sys

    sys.path.insert(0, str(REPO / "scripts"))
    from provenance_artifacts import compute_artifact_sha256

    artifact = {
        "schema": "avenize.convergence.probe_artifact",
        "probe_version": "1",
        "candidate_sha": _git("rev-parse", "HEAD"),
        "candidate_tree_sha": _git("rev-parse", "HEAD^{tree}"),
        "project_ref": "fixture",
        "target": "https://fixture.supabase.co",
        "captured_at": "2026-01-01T00:00:00Z",
        "missing": [],
        "signature_drift": [],
        "unknown": [],
        "edge_functions": [],
        "column_drift": [],
        "column_probe_summary": {},
        "summary": {
            "missing": 0,
            "signature_drift": 0,
            "unknown": 0,
            "column_drift_tables": 0,
            "edge_functions_missing": [],
            "edge_functions_preflight_failed": [],
        },
    }
    artifact["artifact_sha256"] = compute_artifact_sha256(artifact)
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(json.dumps(artifact, indent=2, sort_keys=True) + "\n")
    return artifact["artifact_sha256"]


def build_bound_approval(
    tmp: Path,
    reviewed: list[str],
    *,
    extra: dict | None = None,
) -> tuple[dict, dict]:
    """Return (approval_dict, env_overrides) bound to a real artifact.

    `env_overrides` points the validator/approver at the fixture artifact and the
    real contract manifest, and sets REPO_ROOT so migration hashes resolve.
    """
    artifact_path = tmp / "probe_artifact.json"
    artifact_sha = write_bound_artifact(artifact_path)

    hashes = {
        m: hashlib.sha256((REPO / "supabase" / "migrations" / m).read_bytes()).hexdigest()
        for m in reviewed
    }
    manifest = REPO / "supabase" / "contract" / "production_contract.json"
    approval = {
        "schema": "avenize.convergence.approval",
        "candidate_sha": _git("rev-parse", "HEAD"),
        "candidate_tree_sha": _git("rev-parse", "HEAD^{tree}"),
        "probe_artifact_sha256": artifact_sha,
        "probe_captured_at": "2026-01-01T00:00:00Z",
        "project_ref": "fixture",
        "contract_manifest_sha256": hashlib.sha256(manifest.read_bytes()).hexdigest(),
        "reviewed_apply_set": reviewed,
        "migration_sha256": hashes,
    }
    if extra:
        approval.update(extra)
    env = {
        "REPO_ROOT": str(REPO),
        "PROBE_ARTIFACT_FILE": str(artifact_path),
        "CONTRACT_MANIFEST_FILE": str(manifest),
    }
    return approval, env
