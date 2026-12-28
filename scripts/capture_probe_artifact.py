#!/usr/bin/env python3
"""capture_probe_artifact.py - capture a live probe as committed evidence.

Runs the two production verifiers READ-ONLY, then writes
`supabase/contract/probe_artifact.json`: a self-hashed, candidate-bound record of
exactly what the live project reported. This file is committed, so anyone can
re-derive the plan from it without production credentials.

    eval "$(node scripts/lib/live-bundle-env.mjs)"
    python3 scripts/capture_probe_artifact.py

The artifact is the *only* accepted input to planning (issue #614). Credentials
are never written: the verifiers emit findings, not keys, and this script copies
only those findings.

The verifiers write their raw reports to a scratch directory rather than over the
tracked `column_drift_report.json`. That keeps the working tree clean at the
moment the candidate commit is resolved - otherwise the probe's own output would
make the tree dirty and the clean-checkout guard would refuse every capture.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from provenance_artifacts import (  # noqa: E402
    PROBE_ARTIFACT,
    ROOT,
    ProvenanceError,
    build_artifact,
    compute_artifact_sha256,
)


def _run(script: str, out: Path, *extra: str) -> int:
    proc = subprocess.run(
        [sys.executable, str(ROOT / "scripts" / script), "--json", str(out), *extra],
        capture_output=True,
        text=True,
    )
    if proc.returncode not in (0, 1):
        # 0 = clean, 1 = drift present (expected and informative). Anything else
        # means the probe itself failed and the evidence would be meaningless.
        sys.stderr.write(proc.stdout)
        sys.stderr.write(proc.stderr)
        raise SystemExit(f"ERROR: {script} exited {proc.returncode}; refusing to capture")
    return proc.returncode


def main() -> int:
    print("capturing live probe evidence (read-only)...")
    # The column probe refuses an "inconclusive" run by default: with only the
    # publishable key most columns answer 42501 (permission denied) rather than
    # 42703 (does not exist), so `ok` is 0 and the guard cannot tell a reached
    # endpoint from an unreachable one. `--allow-inconclusive` is legitimate
    # HERE because the drift list stays definitive either way - PostgREST
    # validates the select list against the schema before RLS, so a missing
    # column is 42703 regardless of read permission. The mode is recorded in the
    # artifact so a reviewer can see which key class produced the evidence.
    service_key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
    col_extra = () if service_key else ("--allow-inconclusive",)
    col_mode = "service_role" if service_key else "publishable_read_only"

    with tempfile.TemporaryDirectory() as td:
        verify_path = Path(td) / "verification_report.json"
        col_path = Path(td) / "column_drift_report.json"
        # `--include-backend` is the scope the contract is defined at: objects the
        # frontend OR an edge function actually references. Probing the full
        # manifest instead would report every unreferenced object as "missing"
        # (observed: 100 vs 18) and inflate the plan with objects the application
        # never uses.
        _run("verify_production_contract.py", verify_path, "--include-backend")
        _run("verify_production_columns.py", col_path, *col_extra)

        report = json.loads(verify_path.read_text())
        columns = json.loads(col_path.read_text())

    try:
        artifact = build_artifact(report, columns)
    except ProvenanceError as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
        return exc.code

    artifact["column_probe_mode"] = col_mode
    artifact["artifact_sha256"] = compute_artifact_sha256(artifact)

    PROBE_ARTIFACT.write_text(json.dumps(artifact, indent=2, sort_keys=True) + "\n")
    s = artifact["summary"]
    print(f"wrote {PROBE_ARTIFACT.relative_to(ROOT)}")
    print(f"  project      : {artifact['project_ref']}")
    print(f"  candidate    : {artifact['candidate_sha'][:12]} (tree {artifact['candidate_tree_sha'][:12]})")
    print(f"  findings     : missing={s['missing']} drift={s['signature_drift']} "
          f"unknown={s['unknown']} column_tables={s['column_drift_tables']} "
          f"edge_missing={len(s['edge_functions_missing'])}")
    # Print the canonical digest so a reviewer can compare it out of band.
    print(f"  artifact sha : {artifact['artifact_sha256']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

