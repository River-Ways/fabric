#!/usr/bin/env python3
"""Regression tests: a status signal must never report success without success.

Covers the two fail-open defects found in production assurance tooling:

  A. verify_production_contract.table_exists() certified a table as present when
     the request was DENIED (HTTP 401), because every non-404 code returned True.
  B. rpc_status() did the same for functions: any non-PGRST202 response, including
     401/403, was read as proof the function resolved.

Both are reproduced here against the REAL functions (not a reimplementation), so
the test fails if the defect is reintroduced. The migration-runner equivalent is
covered by scripts/test_convergence_guards.sh plus the runner refusal test below.

Run: python3 scripts/test_fail_closed_verification.py
Exit: 0 all pass, 1 any failure.
"""
import importlib.util
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location(
    "vpc", ROOT / "scripts" / "verify_production_contract.py")
vpc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vpc)

PASS, FAIL = [], []


def check(name, cond, detail=""):
    (PASS if cond else FAIL).append(name)
    print(f"  {'ok  ' if cond else 'FAIL'} {name}" + (f"  {detail}" if detail else ""))


def fake_request_factory(code, body='{"message":"denied"}'):
    """Replace the HTTP layer so no network is touched."""
    def _req(url, key, method="GET", payload=None):
        return code, body
    return _req


# ---------------------------------------------------------------- A. table_exists
print("table_exists: access failure must not certify existence")
for code, expected, why in [
    (401, None, "denied -> UNKNOWN (was: True, the false pass)"),
    (403, None, "forbidden -> UNKNOWN (was: True, the false pass)"),
    (500, None, "server fault -> UNKNOWN (was: True)"),
    (404, False, "PostgREST did not resolve it -> ABSENT"),
    (400, True,  "resolved, request rejected -> PRESENT"),
    (200, True,  "resolved -> PRESENT"),
    (0,   None,  "transport failure -> UNKNOWN"),
]:
    vpc.request = fake_request_factory(code)
    got = vpc.table_exists("http://x", "t", "k")
    check(f"HTTP {code} -> {expected}", got is expected, f"got {got!r}; {why}")

# The original defect, stated as the exact regression: a nonexistent object
# behind a rejected key. Both must be UNKNOWN, never True.
vpc.request = fake_request_factory(401, '{"message":"Invalid API key"}')
check("nonexistent object behind a rejected key is NOT reported present",
      vpc.table_exists("http://x", "totally_nonexistent_xyz", "bad") is not True)

# ---------------------------------------------------------------- B. rpc_status
print("rpc_status: access failure must not certify existence")
for code, expected, why in [
    (401, None, "denied -> UNKNOWN (was: True, the false pass)"),
    (403, None, "forbidden -> UNKNOWN (was: True, the false pass)"),
    (500, None, "server fault -> UNKNOWN (was: True)"),
    (400, True, "resolved, business validation rejected -> PRESENT"),
    (409, True, "resolved, conflict -> PRESENT"),
]:
    vpc.request = fake_request_factory(code, '{"message":"x"}')
    exists, _ = vpc.rpc_status("http://x", "f", "k", ["p int4"])
    check(f"HTTP {code} -> {expected}", exists is expected, f"got {exists!r}; {why}")

# PGRST202 must still mean absent (the authoritative missing signal).
vpc.request = fake_request_factory(404, '{"code":"PGRST202","details":"no matches found in the schema cache"}')
exists, _ = vpc.rpc_status("http://x", "f", "k", ["p int4"])
check("PGRST202 -> ABSENT", exists is False, f"got {exists!r}")

# ------------------------------------------------- C. catalog is separate evidence
print("catalog_lookup: unavailable catalog stays UNKNOWN, never guesses")
import os
_saved = os.environ.pop("SUPABASE_DB_URL", None)
check("no SUPABASE_DB_URL -> no verdicts (stays UNKNOWN)", vpc.catalog_lookup({"table": ["t"]}) == {})
if _saved:
    os.environ["SUPABASE_DB_URL"] = _saved

# ------------------------------------------------- D. retired runner refuses
print("apply_migrations_live.sh: retired path must refuse")
r = subprocess.run(["bash", str(ROOT / "scripts" / "apply_migrations_live.sh")],
                   capture_output=True, text=True, timeout=60)
check("retired runner exits nonzero", r.returncode != 0, f"exit {r.returncode}")
check("retired runner applies nothing", "is RETIRED" in (r.stderr + r.stdout))
check("retired runner points at the approved path",
      "apply_convergence_plan.sh" in (r.stderr + r.stdout))

print("apply_migrations_fixture.sh: isolation and fail-closed")
fx = ROOT / "scripts" / "apply_migrations_fixture.sh"
for target, expected, why in [
    ("postgresql://u:p@db.kgsgqvatyleetyquffya.supabase.co:5432/postgres", 3, "supabase host refused"),
    ("postgresql://u:p@evil.example.com:5432/db", 3, "non-local host refused"),
    ("postgresql://u:p@localhost:5432/db", 2, "missing migrations dir -> nonzero"),
]:
    r = subprocess.run(["bash", str(fx), "--target", target, "--dir", "/nonexistent"],
                       capture_output=True, text=True, timeout=60)
    check(why, r.returncode == expected, f"exit {r.returncode} (want {expected})")

print()
print(f"passed: {len(PASS)} | failed: {len(FAIL)}")
if FAIL:
    for f in FAIL:
        print(f"  FAILED: {f}")
    sys.exit(1)
print("FAIL-CLOSED VERIFICATION: ALL PASS")
