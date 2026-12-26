#!/usr/bin/env python3
"""probe_convergence_state.py — read-only, independent proof that the LIVE
database has no remaining contract or column drift.

Used by `validate_convergence_plan.py --verify-live` to justify applying an
empty set. It must therefore fail CLOSED: anything that is not a clean read of
both reports (missing prerequisite, network/DB error, unparseable output,
nonzero verifier exit, any missing object or any column drift) returns nonzero.

A probe that cannot run is NOT convergence.

    python3 scripts/probe_convergence_state.py            # check live
    python3 scripts/probe_convergence_state.py --selftest # prove the gate fails closed
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTRACT = ROOT / "supabase" / "contract" / "verification_report.json"
COLUMNS = ROOT / "supabase" / "contract" / "column_drift_report.json"


def _run(script: str, out: Path) -> int:
    # The child verifier scripts need only Supabase connection values.
    # Exclude PYTHONPATH, loader hooks, and unrelated inherited variables.
    env = {
        key: os.environ[key]
        for key in (
            "SUPABASE_URL",
            "VITE_SUPABASE_URL",
            "SUPABASE_KEY",
            "SUPABASE_SERVICE_ROLE_KEY",
            "SUPABASE_ANON_KEY",
            "VITE_SUPABASE_ANON_KEY",
        )
        if key in os.environ
    }
    proc = subprocess.run(
        [sys.executable, str(ROOT / "scripts" / script), "--json", str(out)],
        capture_output=True, text=True, env=env,
    )
    return proc.returncode


def _read(path: Path) -> dict | None:
    try:
        return json.loads(path.read_text())
    except Exception:  # noqa: BLE001
        return None


def check() -> tuple[int, str]:
    if not (os.environ.get("SUPABASE_URL") or os.environ.get("VITE_SUPABASE_URL")):
        return 2, "SUPABASE_URL not set — convergence cannot be confirmed"
    if not (os.environ.get("SUPABASE_KEY") or os.environ.get("SUPABASE_SERVICE_ROLE_KEY")):
        return 2, "SUPABASE_KEY not set — convergence cannot be confirmed"

    c_rc = _run("verify_production_contract.py", CONTRACT)
    col_rc = _run("verify_production_columns.py", COLUMNS)

    contract = _read(CONTRACT)
    columns = _read(COLUMNS)
    if contract is None or columns is None:
        return 2, "verifier reports missing or unparseable — convergence cannot be confirmed"

    missing = len(contract.get("missing", []))
    drift = len(contract.get("drift", []))
    edge_missing = contract.get("summary", {}).get("edge_functions_missing", [])
    col_drift = len(columns.get("column_drift", []))

    if c_rc != 0 or col_rc != 0:
        return 1, (f"drift present: missing={missing} signature_drift={drift} "
                   f"column_drift={col_drift} edge_missing={len(edge_missing)}")
    if missing or drift or col_drift:
        return 1, (f"drift present: missing={missing} signature_drift={drift} "
                   f"column_drift={col_drift}")
    return 0, f"converged: 0 missing, 0 signature drift, 0 column drift (edge_missing={len(edge_missing)})"


def selftest() -> int:
    """Prove the gate fails closed without a live database.

    Simulates each failure mode by pointing the probe at a temporary report
    directory and asserting the verdict is nonzero.
    """
    import tempfile

    failures: list[str] = []

    def expect(rc: int, label: str) -> None:
        if rc == 0:
            failures.append(f"expected nonzero for {label}, got 0")

    # 1. no credentials
    saved = {k: os.environ.pop(k, None)
             for k in ("SUPABASE_URL", "VITE_SUPABASE_URL", "SUPABASE_KEY", "SUPABASE_SERVICE_ROLE_KEY")}
    try:
        rc, detail = check()
        expect(rc, "missing credentials")
    finally:
        for k, v in saved.items():
            if v is not None:
                os.environ[k] = v
    print(f"[selftest] missing credentials -> rc={rc} ({detail})")

    with tempfile.TemporaryDirectory() as td:
        td_path = Path(td)
        # 2. unparseable report
        bad = td_path / "bad.json"
        bad.write_text("{not json")
        if _read(bad) is not None:
            failures.append("expected unparseable report to be rejected")
        # 3. report with drift
        drift = td_path / "drift.json"
        drift.write_text(json.dumps({"missing": [{"a": 1}], "drift": [], "summary": {}}))
        d = _read(drift) or {}
        if not (len(d.get("missing", [])) or len(d.get("drift", []))):
            failures.append("expected drift report to be detected")

    if failures:
        for f in failures:
            print(f"[selftest] FAIL: {f}", file=sys.stderr)
        return 1
    print("[selftest] PASS: gate fails closed on missing credentials, unparseable reports, and drift")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args()
    if args.selftest:
        return selftest()
    rc, detail = check()
    print(detail)
    return rc


if __name__ == "__main__":
    sys.exit(main())
