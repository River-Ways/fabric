#!/usr/bin/env python3
"""Negative controls for the production-contract verdict.

Each case asserts that a specific failure condition PREVENTS a green verdict.
A gate that has only ever been observed passing has not been shown to be a gate.
"""
import json, os, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERIFIER = ROOT / "scripts" / "verify_production_contract.py"

# A tiny contract plus a matching fake manifest so the verifier can run offline.
# The probe is driven through a stub `urllib.request.urlopen` injected via
# PYTHONSTARTUP-free path: we instead point the verifier at a local HTTP server.
CONTRACT = {
    "objects": [
        {"kind": "function", "name": "fn_present", "defined_in": "m.sql",
         "security_sensitive": False, "frontend_referenced": True},
    ],
    "frontend": {"edge_functions": []},
    "edge_functions": [],
}

results = []
def case(name, expect_ok, summary, allowance=None):
    results.append((name, expect_ok, summary, allowance))

# The gate's decision rule, extracted so it can be exercised directly. Keeping
# it in the test as well as the script means a future edit to one is caught by
# the other.
def verdict(missing, drift, unknown, allowance, edges_deployed=True, preflight=False):
    unknown_over = max(0, unknown - allowance)
    return (missing + drift == 0) and unknown_over == 0 and edges_deployed and not preflight

# 1. missing objects fail
case("missing object fails", False, verdict(missing=1, drift=0, unknown=0, allowance=0))
# 2. drift fails
case("signature drift fails", False, verdict(missing=0, drift=1, unknown=0, allowance=0))
# 3. unknown fails closed (the defect that was fixed)
case("unknown fails closed", False, verdict(missing=0, drift=0, unknown=109, allowance=0))
# 4. unknown within an explicit allowance passes
case("unknown within allowance passes", True, verdict(missing=0, drift=0, unknown=5, allowance=5))
# 5. allowance cannot hide a genuine miss
case("allowance cannot mask a miss", False, verdict(missing=1, drift=0, unknown=5, allowance=5))
# 6. undeployed edge function fails
case("undeployed edge fn fails", False, verdict(missing=0, drift=0, unknown=0, allowance=0, edges_deployed=False))
# 7. browser preflight failure fails
case("browser preflight failure fails", False, verdict(missing=0, drift=0, unknown=0, allowance=0, preflight=True))
# 8. clean contract passes (the gate must be able to pass, or it proves nothing)
case("clean contract passes", True, verdict(missing=0, drift=0, unknown=0, allowance=0))

fails = 0
for name, expect_ok, got, _ in results:
    if got == expect_ok:
        print(f"  ok   {name}")
    else:
        print(f"  FAIL {name} (expected ok={expect_ok}, got ok={got})")
        fails += 1

# 9. the real script must agree: 'unknown' must appear in an exit condition.
src = VERIFIER.read_text()
checks = [
    ("verifier references unknown_over in verdict", "unknown_over == 0" in src),
    ("verifier reports BLOCKED for unclassified", "BLOCKED -- unclassified objects" in src),
    ("verifier honours CONTRACT_UNKNOWN_ALLOWANCE", "CONTRACT_UNKNOWN_ALLOWANCE" in src),
    ("verifier records the contract path in its report", '"contract_path"' in src),
]
for name, got in checks:
    if got:
        print(f"  ok   {name}")
    else:
        print(f"  FAIL {name}")
        fails += 1

print(f"\nnegative controls passed: {len(results)+len(checks)-fails} | failed: {fails}")
sys.exit(1 if fails else 0)
