#!/usr/bin/env python3
"""Fail on every Gitleaks finding not matched by an exact reviewed fingerprint."""
from __future__ import annotations

import json
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 3:
        print("Usage: check_gitleaks_allowlist.py SANITIZED_REPORT ALLOWLIST", file=sys.stderr)
        return 2
    report_path, allowlist_path = map(Path, sys.argv[1:])
    if not report_path.exists() or not allowlist_path.exists():
        print("Gitleaks sanitized report or allowlist is missing", file=sys.stderr)
        return 2
    try:
        allowlist = json.loads(allowlist_path.read_text(encoding="utf-8"))
        allowed = {
            (entry["fingerprint"], entry["file"], entry["rule_id"])
            for entry in allowlist["entries"]
        }
        reasons = allowlist["reasons"]
    except (OSError, KeyError, TypeError, json.JSONDecodeError) as exc:
        print(f"Gitleaks allowlist is invalid: {exc}", file=sys.stderr)
        return 2

    findings = []
    errors = []
    try:
        for line in report_path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            record = json.loads(line)
            if record.get("error"):
                errors.append(record["error"])
                continue
            findings.append(record)
    except (OSError, json.JSONDecodeError) as exc:
        print(f"Gitleaks sanitized report is invalid: {exc}", file=sys.stderr)
        return 2

    unreviewed = []
    for item in findings:
        key = (item.get("fingerprint"), item.get("file"), item.get("rule_id"))
        if key not in allowed or item.get("file") not in reasons:
            unreviewed.append(item)

    print(
        f"Gitleaks review: {len(findings)} findings, "
        f"{len(findings) - len(unreviewed)} exact-allowlisted, "
        f"{len(unreviewed)} unreviewed, {len(errors)} report errors."
    )
    for item in unreviewed:
        print(
            "UNREVIEWED: "
            f"rule={item.get('rule_id')} file={item.get('file')} "
            f"commit={str(item.get('commit') or '')[:12]} "
            f"fingerprint={str(item.get('fingerprint') or '')[:16]}"
        )
    for error in errors:
        print(f"REPORT ERROR: {error}")
    return 1 if unreviewed or errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
