#!/usr/bin/env python3
"""Focused regression tests for the Avenize governance verdict calculator."""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from scripts.governance import avenize_governance as governance  # noqa: E402


def main() -> int:
    original = governance.CHECKS
    governance.CHECKS = {
        "security.p0": {"severity": "P0", "summary": "Critical security control"},
        "schema.p1": {"severity": "P1", "summary": "Schema integrity"},
        "quality.p2": {"severity": "P2", "summary": "Quality control"},
    }
    try:
        results = {
            "security.p0": {"status": "FAIL", "blocking": True},
            "schema.p1": {"status": "UNKNOWN", "blocking": True},
            "quality.p2": {"status": "FAIL", "blocking": False},
        }
        verdict = governance.compute(results)
        expected = {"P0": 1, "P1": 1, "P2": 1, "P3": 0, "P4": 0}
        if verdict["severity_counts"] != expected:
            raise AssertionError(
                f"severity counts incorrect: expected {expected}, got {verdict['severity_counts']}"
            )
        if verdict["result"] != "RELEASE BLOCKED":
            raise AssertionError("blocking P0/P1 findings must block release")
        if [item["rule"] for item in verdict["blocking_failures"]] != ["security.p0"]:
            raise AssertionError("blocking failure must retain its own rule identity")
        if [item["rule"] for item in verdict["blocking_unknown"]] != ["schema.p1"]:
            raise AssertionError("blocking UNKNOWN must retain its own rule identity")
        if [item["rule"] for item in verdict["warnings"]] != ["quality.p2"]:
            raise AssertionError("non-blocking findings must remain warnings")
        print("PASS: governance severity counts are attributed to each rule.")
        print("PASS: blocking failures, UNKNOWN findings, and warnings remain distinct.")
        return 0
    finally:
        governance.CHECKS = original


if __name__ == "__main__":
    raise SystemExit(main())
