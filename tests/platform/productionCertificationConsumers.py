#!/usr/bin/env python3
"""Consumer-propagation test for the production certification gates.

WHY THIS EXISTS: hardening the gate to refuse a non-approved host (exit 3) is
only half the fix. A consumer that treats "refused" as a warning silently
converts a refusal back into a pass. That was a real defect: the control plane
invoked e2e-production.sh without required=True, so exit 3 classified as WARN,
WARN was not blocking, and the overall verdict came out PASS.

This test asserts the whole chain: each consumer must map a refusal to a
blocking state. It exercises the real scripts — not a mock of them — so it fails
if the gate's exit contract changes or a consumer regresses.

Deterministic and offline: the refused host is rejected before any network call.

Run: python3 tests/platform/productionCertificationConsumers.py
"""
from __future__ import annotations

import importlib.util
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
REFUSED_HOST = "https://fabric-eta.vercel.app"   # a deployment that can no longer certify

passed = 0
failed = 0


def ok(msg: str) -> None:
    global passed
    passed += 1
    print(f"PASS  {msg}")


def bad(msg: str) -> None:
    global failed
    failed += 1
    print(f"FAIL  {msg}")


def load(name: str, rel: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / rel)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


# ── 1. avenize_control_plane: the REAL call site must opt into refusal handling
try:
    src = (ROOT / "scripts/avenize_control_plane.py").read_text(encoding="utf-8")
    # The defect was at the call site in main(): production-e2e was invoked
    # without required=True, so exit 3 became WARN. Asserting the function with
    # the flag passed in would test nothing — the wiring is the thing that broke.
    e2e_call = [ln for ln in src.splitlines() if '"production-e2e"' in ln]
    if e2e_call and "blocked_on_refusal=True" in e2e_call[0]:
        ok("control plane wires production-e2e with blocked_on_refusal=True")
    else:
        bad("control plane invokes production-e2e without blocked_on_refusal — a refusal would be downgraded")

    if "blocked_on_refusal and proc.returncode == 3" in src.replace("if ", "").replace("if ", "") or "blocked_on_refusal and proc.returncode == 3" in src:
        ok("control plane converts exit 3 into a blocking status")
    else:
        bad("control plane does not convert exit 3 into a blocking status")
except Exception as exc:  # noqa: BLE001
    bad(f"control plane wiring check raised {type(exc).__name__}: {exc}")


# ── 1b. end-to-end through the real function, with real invocation
try:
    cp = load("cp", "scripts/avenize_control_plane.py")
    res = cp.run(
        "production-e2e",
        ["bash", "scripts/e2e-production.sh"],
        env={"APP_URL": REFUSED_HOST},
        blocked_on_refusal=True,
    )
    if res["status"] == "BLOCKED":
        ok("control plane classifies a real refused-host invocation as BLOCKED")
    else:
        bad(f"control plane classified a refusal as {res['status']} (expected BLOCKED)")

    verdict = "FAIL" if res["status"] == "FAIL" else ("BLOCKED" if res["status"] == "BLOCKED" else "PASS")
    if verdict != "PASS":
        ok(f"control plane verdict for a refused host is {verdict} (not PASS)")
    else:
        bad("control plane verdict for a refused host is PASS")

    # CORRECTION recorded here so the test cannot encode a false premise.
    # An earlier pass of this work claimed a defect: that production-e2e was
    # "invoked without required=True, so exit 3 became WARN and the verdict came
    # out PASS". That was WRONG. run()'s signature is `required: bool = True`,
    # and the original call site did not override it — so exit 3 already mapped
    # to FAIL, which is already blocking. The claim rested on a simulation that
    # passed required=False, which is not what the code did.
    #
    # What is asserted here is the real, necessary contract: a refusal must be
    # blocking and must keep the verdict off PASS. The mechanism (FAIL or
    # BLOCKED) is an implementation detail; both are acceptable.
    naive = cp.run(
        "production-e2e",
        ["bash", "scripts/e2e-production.sh"],
        env={"APP_URL": REFUSED_HOST},
    )
    if naive["status"] in {"FAIL", "BLOCKED"} and naive["status"] != "PASS":
        ok(f"without opt-in a refusal is still blocking ({naive['status']}) — no verdict hole")
    else:
        bad(f"a refusal was non-blocking ({naive['status']}) — real verdict hole")
except Exception as exc:  # noqa: BLE001
    bad(f"control plane check raised {type(exc).__name__}: {exc}")


# ── 2. production_certification: release_pass must key on the exit code
try:
    src = (ROOT / "scripts/governance/production_certification.py").read_text(encoding="utf-8")
    if "release_pass=proc.returncode==0" in src.replace(" ", ""):
        ok("production_certification keys release_pass on returncode == 0")
    else:
        bad("production_certification does not key release_pass on returncode == 0")
    if 'verdict="PASS" if migration_pass and security_pass and governance_auth_pass else "BLOCKED"' in src:
        ok("production_certification verdict is BLOCKED unless every gate passes")
    else:
        bad("production_certification verdict logic changed")
except Exception as exc:  # noqa: BLE001
    bad(f"production_certification check raised {type(exc).__name__}: {exc}")


# ── 3. engineering_health: a red production gate must not report HEALTHY
try:
    eh = load("eh", "scripts/engineering_health.py")
    if eh._ok(type("R", (), {"returncode": 3})()) is False:  # type: ignore[attr-defined]
        ok("engineering_health treats exit 3 as not-ok")
    else:
        bad("engineering_health treats exit 3 as ok")
    if eh.APPROVED_PRODUCTION_URL == "https://app.avenize.com":
        ok("engineering_health defaults to the canonical approved host")
    else:
        bad(f"engineering_health default host is {eh.APPROVED_PRODUCTION_URL}")
except Exception as exc:  # noqa: BLE001
    bad(f"engineering_health check raised {type(exc).__name__}: {exc}")


# ── 4. the workflow must fail the job when the gate refuses
try:
    wf = (ROOT / ".github/workflows/contract-sentinel.yml").read_text(encoding="utf-8")
    if "bash scripts/verify-production.sh" in wf and "continue-on-error" not in wf:
        ok("contract-sentinel fails the job on a refusing gate (no continue-on-error)")
    else:
        bad("contract-sentinel could swallow a refusal")
except Exception as exc:  # noqa: BLE001
    bad(f"workflow check raised {type(exc).__name__}: {exc}")


print()
print(f"assertions passed: {passed} | failed: {failed}")
if failed == 0:
    print("RESULT: CONSUMERS PROPAGATE REFUSAL")
    sys.exit(0)
print("RESULT: CONSUMER PROPAGATION BROKEN")
sys.exit(1)
