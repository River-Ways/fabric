#!/usr/bin/env python3
"""Avenize Control Plane.

One deterministic command for the engineering contract. It composes the
existing contract, schema, edge-function, security, governance and production
checks and turns silent/partial verification into an explicit
PASS/BLOCKED/FAIL report.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPORT = ROOT / "governance" / "reports" / "control-plane.json"
DEFAULT_APP_URL = "https://app.avenize.com"
MAX_OUTPUT_TAIL_CHARS = 12_000


def run(name: str, command: list[str], *, required: bool = True, env: dict[str, str] | None = None) -> dict:
    started = time.time()
    try:
        proc = subprocess.run(command, cwd=ROOT, env={**os.environ, **(env or {})}, text=True, capture_output=True, timeout=900)
        output = (proc.stdout + "\n" + proc.stderr).strip()
        status = (
            "PASS" if proc.returncode == 0
            else "BLOCKED" if proc.returncode == 2
            else ("FAIL" if required else "WARN")
        )
        return {"name": name, "status": status, "exit_code": proc.returncode, "duration_seconds": round(time.time() - started, 2), "output_tail": output[-MAX_OUTPUT_TAIL_CHARS:]}
    except Exception as exc:
        return {"name": name, "status": "FAIL" if required else "WARN", "exit_code": None, "duration_seconds": round(time.time() - started, 2), "output_tail": f"{type(exc).__name__}: {exc}"}


def configured(*names: str) -> bool:
    return all(bool(os.environ.get(name)) for name in names)


def opt_in_check(
    name: str,
    *,
    enabled: bool,
    prerequisites_ready: bool,
    command: list[str],
    guidance: str,
    env: dict[str, str] | None = None,
) -> dict:
    """Run privileged production checks only after explicit opt-in.

    Disabled means intentionally skipped, not blocked. Once explicitly enabled,
    missing prerequisites remain a required BLOCKED result.
    """
    if not enabled:
        return {
            "name": name,
            "status": "SKIPPED",
            "required": False,
            "exit_code": None,
            "output_tail": f"Intentionally skipped: explicit production opt-in was not supplied. {guidance}",
        }
    if not prerequisites_ready:
        return {
            "name": name,
            "status": "BLOCKED",
            "required": True,
            "exit_code": None,
            "output_tail": f"Explicit production opt-in was supplied, but required prerequisites are missing. {guidance}",
        }
    result = run(name, command, required=True, env=env)
    result["required"] = True
    return result


def main() -> int:
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    checks: list[dict] = []
    production_bundle_matches = os.environ.get("AVENIZE_PRODUCTION_BUNDLE_TARGET_MATCH", "").strip().lower() == "true"
    checks.append({
        "name": "production-app-backend-target",
        "status": "PASS" if production_bundle_matches else "BLOCKED",
        "required": True,
        "output_tail": (
            "Live application bundle matches the canonical production Supabase URL and public key."
            if production_bundle_matches else
            "Live application bundle does not match the canonical production Supabase URL and public key. "
            "Static checks may run, but production application/backend integrity remains blocked."
        ),
    })
    checks.append(run("contract-manifest", [sys.executable, "scripts/generate_contract_manifest.py"]))
    checks.append(run("schema-drift", [sys.executable, "scripts/check_schema_drift.py"]))
    checks.append(run("rpc-signatures", [sys.executable, "scripts/audit_rpc_signatures.py"]))
    checks.append(run("edge-functions", ["bash", "scripts/check_edge_functions.sh"]))
    checks.append(run("governance-schema", [sys.executable, "scripts/verify_governance_schema.py"]))
    checks.append(run("security-launch-audit", [sys.executable, "scripts/security_launch_audit.py"]))
    checks.append(run("e2e-safety-tests", [sys.executable, "-m", "unittest", "discover", "-s", "tests/security", "-p", "test_e2e_*.py"]))
    checks.append(run("historical-secret-scanner-regressions", [sys.executable, "-m", "unittest", "discover", "-s", "tests/security", "-p", "test_historical_secret_scan.py"]))
    checks.append(run("production-e2e-shell-syntax", ["bash", "-n", "scripts/e2e-production.sh"]))
    checks.append(run("dependency-audit", ["npm", "audit", "--omit=dev", "--audit-level=high"]))
    checks.append(run("typecheck", ["npm", "run", "typecheck"]))
    checks.append(run("lint", ["npm", "run", "lint"]))
    checks.append(run("unit-tests", ["npm", "run", "test:unit"]))
    checks.append(run("build", ["npm", "run", "build"]))

    certification_opt_in = os.environ.get("AVENIZE_ENABLE_PRODUCTION_CERTIFICATION", "").strip().lower() == "true"
    checks.append(opt_in_check(
        "production-certification",
        enabled=certification_opt_in,
        prerequisites_ready=configured("SUPABASE_URL", "SUPABASE_KEY"),
        command=[sys.executable, "scripts/governance/production_certification.py"],
        guidance=(
            "Certification can provision a temporary production identity and grant it River Ways platform-admin access; "
            "only enable it when that controlled mutation and verified cleanup are explicitly authorised."
        ),
    ))

    app_url = os.environ.get("APP_URL", DEFAULT_APP_URL)
    e2e_opt_in = os.environ.get("AVENIZE_ENABLE_PRODUCTION_E2E", "").strip().lower() == "true"
    e2e_ready = (
        configured("SUPABASE_URL", "SUPABASE_KEY", "SUPABASE_SERVICE_ROLE_KEY")
        or configured("APP_URL", "E2E_EMAIL", "E2E_PASSWORD")
    )
    checks.append(opt_in_check(
        "production-e2e",
        enabled=e2e_opt_in,
        prerequisites_ready=e2e_ready,
        command=["bash", "scripts/e2e-production.sh"],
        env={"APP_URL": app_url},
        guidance=(
            "Production E2E may provision a disposable user/business, write CRM/task/calendar records, and initialise checkout; "
            "only enable it with explicit authorisation and verified cleanup prerequisites."
        ),
    ))

    blocking = [c for c in checks if c["status"] in {"FAIL", "BLOCKED"}]
    failed = [c for c in checks if c["status"] == "FAIL"]
    blocked = [c for c in checks if c["status"] == "BLOCKED"]
    skipped = [c for c in checks if c["status"] == "SKIPPED"]
    verdict = "FAIL" if failed else ("BLOCKED" if blocked else "PASS")
    report = {"schema_version": 3, "generated_at_epoch": int(time.time()), "verdict": verdict, "live_verification": "CONFIGURED" if configured("SUPABASE_URL", "SUPABASE_KEY") else "NOT_CONFIGURED", "blocking_checks": [c["name"] for c in blocking], "failed_checks": [c["name"] for c in failed], "blocked_checks": [c["name"] for c in blocked], "skipped_checks": [c["name"] for c in skipped], "checks": checks}
    REPORT.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    return 1 if failed else (2 if blocked else 0)


if __name__ == "__main__":
    raise SystemExit(main())
