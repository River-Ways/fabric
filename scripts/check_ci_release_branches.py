#!/usr/bin/env python3
"""Guard the canonical CI pull_request trigger for pre-ads release branches.

This intentionally uses only the Python standard library. It checks the small
YAML fragment we own and includes negative fixtures so an always-failing or
vacuous guard cannot pass.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

REQUIRED = {
    "main",
    "release/pre-ads-combined",
    "reconcile/pre-ads-final-certification",
}


def branches_in_workflow(source: str) -> set[str]:
    match = re.search(
        r"(?ms)^  pull_request:\s*\n(?P<body>.*?)(?=^\S|\Z)",
        source,
    )
    if not match:
        return set()
    body = match.group("body")
    branch_block = re.search(
        r"(?ms)^    branches:\s*\n(?P<items>(?:^      - .*\n)+)",
        body,
    )
    if branch_block:
        return {
            value.strip().strip("'\\\"")
            for value in re.findall(r"(?m)^      - (.+?)\s*$", branch_block.group("items"))
        }
    inline = re.search(r"(?m)^    branches:\s*\[([^]]*)\]", body)
    if not inline:
        return set()
    return {item.strip().strip("'\\\"") for item in inline.group(1).split(",") if item.strip()}


def valid(source: str) -> bool:
    return REQUIRED.issubset(branches_in_workflow(source))


def self_test() -> None:
    good = """on:
  pull_request:
    branches:
      - main
      - release/pre-ads-combined
      - reconcile/pre-ads-final-certification
"""
    assert valid(good), "positive fixture must pass"
    for removed in REQUIRED:
        bad = good.replace(f"      - {removed}\n", "")
        assert not valid(bad), f"negative fixture must fail when {removed!r} is absent"
    assert not valid("on:\n  push:\n    branches: [main]\n"), "missing trigger must fail"
    print(f"self-test: {len(REQUIRED) + 2}/{len(REQUIRED) + 2} fixtures behaved")


def main() -> int:
    self_test()
    path = Path(".github/workflows/ci.yml")
    if not path.is_file():
        print(f"ERROR: {path} not found", file=sys.stderr)
        return 2
    source = path.read_text(encoding="utf-8")
    missing = REQUIRED - branches_in_workflow(source)
    if missing:
        print("ERROR: CI pull_request trigger is missing: " + ", ".join(sorted(missing)), file=sys.stderr)
        return 1
    print("PASS: canonical CI covers main and both pre-ads release integration branches")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
