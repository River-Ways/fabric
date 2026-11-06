#!/usr/bin/env python3
"""Regression tests for the Avenize governance engine.

Two defects were reproduced on 2026-10-25 and are covered here:

1. Severity attribution. ``compute()`` counted every FAIL/UNKNOWN against the
   severity of whichever rule the preceding loop happened to leave in the
   ``meta`` variable — i.e. the last rule in sorted order. In the ``security``
   mode output the only failing rule was ``security.dependency`` (P2) but the
   report printed ``SEVERITY: P1=1``. A release report that mislabels its own
   failure severity is misleading, so the count must read each rule's own
   severity.

2. Production dependency surface. ``package.json`` pinned dompurify to
   ``^3.4.16`` through ``overrides``, and the lockfile resolved exactly
   3.4.16 — inside the vulnerable range (``<=3.4.16``) of GHSA-cg2g-xh64-v4q7
   (critical), GHSA-mrv2-3pqr-j5jr (high) and GHSA-c6gr-qvv4-5v3f (low).
   ``npm audit --omit=dev`` therefore failed the ``security.dependency`` rule
   on the shipped runtime surface.

Verdict semantics themselves were NOT a defect and are locked in by tests 3–5:
a non-blocking rule failing is a warning (exit 0), a blocking FAIL or a blocking
UNKNOWN always blocks release (never a false green).

Run:  python3 scripts/governance/test_governance_engine.py
Exit: 0 = all assertions hold, 1 = regression present.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))

from avenize_governance import compute  # noqa: E402
from checks import CHECKS  # noqa: E402

FAILURES: list[str] = []


def check(name: str, condition: bool, detail: str = "") -> None:
    if condition:
        print(f"  PASS  {name}")
    else:
        FAILURES.append(name)
        print(f"  FAIL  {name}{'  — ' + detail if detail else ''}")


def _version_tuple(v: str) -> tuple[int, ...]:
    parts = []
    for chunk in v.split("."):
        digits = ""
        for ch in chunk:
            if ch.isdigit():
                digits += ch
            else:
                break
        parts.append(int(digits or 0))
    return tuple(parts)


def test_severity_attribution() -> None:
    """A P2 advisory failure must be counted as P2, not as the last rule's severity."""
    results = {
        "money.pricing.constitution": {"status": "PASS", "blocking": True},
        "security.dependency": {"status": "FAIL", "blocking": False},
        "security.secrets": {"status": "PASS", "blocking": True},
        "security.session.lifecycle": {"status": "PASS", "blocking": True},
        "supabase.drift": {"status": "PASS", "blocking": True},
    }
    counts = compute(results)["severity_counts"]
    check(
        "severity: failing rule counted under its own severity (P2)",
        counts["P2"] == 1 and counts["P1"] == 0,
        f"got {counts}",
    )
    check("severity: no phantom higher severities", counts["P0"] == 0, f"got {counts}")


def test_severity_attribution_multiple_rules() -> None:
    """Each failing rule contributes to its own bucket, across statuses."""
    results = {
        "security.dependency": {"status": "FAIL", "blocking": False},      # P2
        "routes.integrity": {"status": "UNKNOWN", "blocking": False},      # P2
        "primitives.canonical": {"status": "FAIL", "blocking": False},     # P1
        "security.secrets": {"status": "PASS", "blocking": True},          # P0
    }
    counts = compute(results)["severity_counts"]
    check(
        "severity: mixed FAIL/UNKNOWN map to their own buckets",
        counts == {"P0": 0, "P1": 1, "P2": 2, "P3": 0, "P4": 0},
        f"got {counts}",
    )


def test_verdict_semantics() -> None:
    """Blocking FAIL blocks; non-blocking FAIL warns; blocking UNKNOWN never greens."""
    blocking_fail = compute({"security.secrets": {"status": "FAIL", "blocking": True}})
    check("verdict: blocking FAIL -> RELEASE BLOCKED", blocking_fail["result"] == "RELEASE BLOCKED")
    check("verdict: blocking FAIL carries an exact reason", "FAIL:security.secrets" in blocking_fail["reasons"])

    warning = compute({"security.dependency": {"status": "FAIL", "blocking": False}})
    check("verdict: non-blocking FAIL stays a warning (exit 0)", warning["result"] == "RELEASE APPROVED")
    check("verdict: non-blocking FAIL is reported as a warning", len(warning["warnings"]) == 1)

    blocking_unknown = compute({"routes.integrity": {"status": "UNKNOWN", "blocking": True}})
    check(
        "verdict: blocking UNKNOWN -> RELEASE BLOCKED (no false green)",
        blocking_unknown["result"] == "RELEASE BLOCKED",
    )


def test_production_dependency_pin() -> None:
    """The shipped dependency surface must not pin dompurify inside the vulnerable range."""
    advisory_fixed_in = (3, 4, 17)  # first release after <=3.4.16 advisories
    pkg = json.loads((ROOT / "package.json").read_text(encoding="utf-8"))
    override = (pkg.get("overrides") or {}).get("dompurify")
    check("dependency: dompurify override present", bool(override), f"got {override!r}")
    if override:
        floor = _version_tuple(override.lstrip("^~>=< "))
        check(
            "dependency: override floor is patched (>=3.4.17)",
            floor >= advisory_fixed_in,
            f"override {override} resolves below {advisory_fixed_in}",
        )

    lock = json.loads((ROOT / "package-lock.json").read_text(encoding="utf-8"))
    entry = (lock.get("packages") or {}).get("node_modules/dompurify") or {}
    locked = entry.get("version")
    check("dependency: lockfile pins dompurify", bool(locked), f"got {locked!r}")
    if locked:
        check(
            "dependency: locked dompurify is outside the vulnerable range",
            _version_tuple(locked) >= advisory_fixed_in,
            f"locked {locked} is within <=3.4.16 (GHSA-cg2g-xh64-v4q7)",
        )


def test_severity_metadata_is_sane() -> None:
    """Every registered rule declares a severity the report can count."""
    bad = [rid for rid, meta in CHECKS.items() if meta.get("severity") not in {"P0", "P1", "P2", "P3", "P4"}]
    check("registry: every rule has a reportable severity", not bad, f"{bad}")
    check("registry: security.dependency is a dependency audit", CHECKS["security.dependency"]["fn"].__name__
          == "check_production_dependency_vulnerabilities")


def main() -> int:
    print("governance engine regression tests")
    test_severity_attribution()
    test_severity_attribution_multiple_rules()
    test_verdict_semantics()
    test_production_dependency_pin()
    test_severity_metadata_is_sane()
    print("-" * 60)
    if FAILURES:
        print(f"{len(FAILURES)} regression(s): {', '.join(FAILURES)}")
        return 1
    print("all assertions hold")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())