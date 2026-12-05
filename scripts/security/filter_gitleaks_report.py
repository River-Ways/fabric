#!/usr/bin/env python3
"""Fail closed on every Gitleaks finding not in the exact reviewed history list."""
from __future__ import annotations

import json
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: filter_gitleaks_report.py REPORT.json ALLOWLIST.json", file=sys.stderr)
        return 2
    report_path, allowlist_path = map(Path, sys.argv[1:])
    raw = report_path.read_text(encoding="utf-8").strip()
    findings = json.loads(raw) if raw else []
    allowlist = json.loads(allowlist_path.read_text(encoding="utf-8"))
    allowed = set(allowlist.get("fingerprints", []))
    failures = []
    used = set()
    for finding in findings:
        fingerprint = finding.get("Fingerprint", "")
        if fingerprint in allowed:
            used.add(fingerprint)
            continue
        failures.append(
            f'{finding.get("RuleID", "unknown")}: '
            f'{finding.get("File", "unknown")}:{finding.get("StartLine", "?")} '
            f'commit={str(finding.get("Commit", ""))[:12]}'
        )
    if failures:
        for item in failures:
            print(f"FAIL: unallowlisted Gitleaks finding: {item}")
        print(f"Gitleaks: {len(findings)} findings, {len(used)} exact historical fingerprints allowed, {len(failures)} blocking")
        return 1
    print(f"PASS: {len(findings)} Gitleaks findings; {len(used)} exact historical fingerprints matched; 0 unallowlisted findings")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
