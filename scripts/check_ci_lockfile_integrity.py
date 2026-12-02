#!/usr/bin/env python3
"""Reject CI workflows that rewrite the committed npm lockfile before npm ci.

npm ci must validate package.json against the committed package-lock.json.
Regenerating the lockfile inside a workflow masks dependency-manifest drift and
makes the CI result non-reproducible.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

FORBIDDEN = re.compile(r"\bnpm\s+install\s+--package-lock-only\b")


def find_lockfile_rewrites(source: str) -> list[tuple[int, str]]:
    findings: list[tuple[int, str]] = []
    for number, line in enumerate(source.splitlines(), start=1):
        stripped = line.lstrip()
        if stripped.startswith("#"):
            continue
        if FORBIDDEN.search(line):
            findings.append((number, line.strip()))
    return findings


def self_test() -> None:
    assert not find_lockfile_rewrites("steps:\n  - run: npm ci\n")
    assert find_lockfile_rewrites(
        "steps:\n  - run: npm install --package-lock-only --ignore-scripts\n"
    )
    assert find_lockfile_rewrites("run: |\n  npm install --package-lock-only\n")
    print("self-test: 3/3 lockfile rewrite fixtures behaved")


def main() -> int:
    self_test()
    root = Path(__file__).resolve().parents[1]
    workflows = root / ".github" / "workflows"
    if not workflows.is_dir():
        print(f"ERROR: workflow directory not found: {workflows}", file=sys.stderr)
        return 2

    failures: list[str] = []
    for path in sorted((*workflows.glob("*.yml"), *workflows.glob("*.yaml"))):
        for line_number, command in find_lockfile_rewrites(
            path.read_text(encoding="utf-8")
        ):
            failures.append(f"{path.relative_to(root)}:{line_number}: {command}")

    if failures:
        print(
            "ERROR: CI must validate the committed package-lock.json with npm ci; "
            "do not regenerate it inside a workflow:",
            file=sys.stderr,
        )
        print("\n".join(failures), file=sys.stderr)
        return 1

    print("PASS: no GitHub Actions workflow rewrites package-lock.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
