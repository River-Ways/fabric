#!/usr/bin/env python3
"""Validate the acceptance register so it cannot silently rot.

The register is the single traceable record of Onboarding Gate and Ads Gate
status. Its value depends entirely on the evidence discipline it declares, so
this script enforces that discipline mechanically:

  * every requirement row carries exactly one of the six allowed statuses;
  * every row carries at least one evidence code from the allowlist;
  * a row may not be VERIFIED on documentation alone - it needs an executed,
    observed or CI-wired result;
  * requirement ids are unique and both gates expose all 15 sections.

Exits 1 on any violation. No network, no database, no dependencies.
"""

from __future__ import annotations

import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REGISTER = ROOT / "docs" / "operations" / "ACCEPTANCE_REGISTER.md"

STATUSES = {
    "FIXED",
    "VERIFIED",
    "INDEPENDENTLY VALIDATED",
    "BLOCKED",
    "NOT STARTED",
    "OPERATOR ACTION REQUIRED",
}

# A VERIFIED row must rest on something stronger than prose.
STRONG_EVIDENCE = ("exec:", "probe:", "suite:")
ALL_EVIDENCE = ("exec:", "probe:", "suite:", "doc:", "impl:", "none:")

# Requirements whose SUBJECT is documentation are legitimately VERIFIED on a
# doc: code alone - the artefact existing is the requirement being met.
DOC_OK = {"ONB-15.11", "ADS-10.11", "ADS-10.12", "ADS-14.10"}

ROW = re.compile(r"^\|\s*((?:ONB|ADS)-\d+\.\d+)\s*\|(.+)$")
SECTION = re.compile(r"^###\s+([34])\.(\d+)\s")


def split_row(body: str) -> list[str]:
    """Split a markdown table row body on unescaped pipes."""
    return [c.strip() for c in re.split(r"(?<!\\)\|", body)]


def main() -> int:
    if not REGISTER.exists():
        print(f"FAIL: register not found at {REGISTER}")
        return 1

    text = REGISTER.read_text(encoding="utf-8")
    errors: list[str] = []
    seen: dict[str, int] = {}
    status_counts: dict[str, Counter[str]] = defaultdict(Counter)
    sections: dict[str, set[int]] = defaultdict(set)
    total = 0

    in_requirements = False

    for lineno, line in enumerate(text.splitlines(), 1):
        sec = SECTION.match(line)
        if sec:
            gate = "ONB" if sec.group(1) == "3" else "ADS"
            sections[gate].add(int(sec.group(2)))
            in_requirements = True
            continue

        if line.startswith("## ") or line.strip() == "---":
            in_requirements = False
            continue

        if not in_requirements:
            continue

        m = ROW.match(line)
        if not m:
            continue

        rid, rest = m.group(1), m.group(2)
        cells = split_row(rest)
        total += 1

        if rid in seen:
            errors.append(f"line {lineno}: duplicate id {rid} (first at line {seen[rid]})")
        seen[rid] = lineno

        if len(cells) < 5:
            errors.append(f"line {lineno}: {rid} has {len(cells)} cells, expected 5")
            continue

        status, evidence = cells[1].strip("* "), cells[3]

        if status not in STATUSES:
            errors.append(f"line {lineno}: {rid} unknown status {status!r}")
            continue

        gate = rid.split("-")[0]
        status_counts[gate][status] += 1

        if not any(code in evidence for code in ALL_EVIDENCE):
            errors.append(f"line {lineno}: {rid} has no evidence code")
            continue

        if (
            status == "VERIFIED"
            and rid not in DOC_OK
            and not any(code in evidence for code in STRONG_EVIDENCE)
        ):
            errors.append(
                f"line {lineno}: {rid} is VERIFIED on documentation-only evidence"
            )

    # Every gate must expose its full section set.
    for gate, expected in (("ONB", range(1, 16)), ("ADS", range(1, 16))):
        missing = sorted(set(expected) - sections[gate])
        if missing:
            errors.append(f"{gate}: missing section(s) {missing}")

    print(f"register: {REGISTER.relative_to(ROOT)}")
    print(f"requirement rows: {total}\n")
    for gate, label in (("ONB", "Onboarding Gate"), ("ADS", "Ads Gate")):
        counts = status_counts[gate]
        passed = counts["VERIFIED"] + counts["INDEPENDENTLY VALIDATED"]
        print(f"{label}: {sum(counts.values())} rows, {passed} passing")
        for status in sorted(STATUSES, key=lambda s: -counts[s]):
            if counts[status]:
                print(f"    {status:<28} {counts[status]:>3}")
        print()

    if errors:
        print(f"FAIL: {len(errors)} problem(s)")
        for err in errors:
            print(f"  - {err}")
        return 1

    print("PASS: register invariants hold")
    return 0


if __name__ == "__main__":
    sys.exit(main())
