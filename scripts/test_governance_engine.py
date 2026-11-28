#!/usr/bin/env python3
"""Focused regression test for the actual governance compute() implementation."""
from __future__ import annotations

import ast
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "scripts" / "governance" / "avenize_governance.py"


def main() -> int:
    tree = ast.parse(SOURCE.read_text(encoding="utf-8"), filename=str(SOURCE))
    compute_node = next(
        (node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == "compute"),
        None,
    )
    if compute_node is None:
        raise AssertionError("governance compute() function not found")

    checks = {
        "security.p0": {"severity": "P0", "summary": "Critical security control"},
        "schema.p1": {"severity": "P1", "summary": "Schema integrity"},
        "quality.p2": {"severity": "P2", "summary": "Quality control"},
    }
    namespace = {"CHECKS": checks}
    module = ast.Module(body=[compute_node], type_ignores=[])
    exec(compile(module, str(SOURCE), "exec"), namespace)
    compute = namespace["compute"]

    results = {
        "security.p0": {"status": "FAIL", "blocking": True},
        "schema.p1": {"status": "UNKNOWN", "blocking": True},
        "quality.p2": {"status": "FAIL", "blocking": False},
    }
    verdict = compute(results)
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

    print("PASS: severity counts are attributed to each rule.")
    print("PASS: blocking failures, UNKNOWN findings, and warnings remain distinct.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
