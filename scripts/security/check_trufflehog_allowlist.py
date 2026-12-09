#!/usr/bin/env python3
"""Fail on verified or unreviewed TruffleHog findings; allow exact reviewed fixtures only."""
from __future__ import annotations

import json
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 3:
        print("Usage: check_trufflehog_allowlist.py SANITIZED_REPORT ALLOWLIST", file=sys.stderr)
        return 2

    report_path, allowlist_path = map(Path, sys.argv[1:])
    if not report_path.exists() or not allowlist_path.exists():
        print("TruffleHog report or exact-fingerprint allowlist is missing")
        return 2

    allowlist = json.loads(allowlist_path.read_text(encoding="utf-8"))
    allowed = {
        (entry["fingerprint"], entry["file"], entry["detector"])
        for entry in allowlist.get("entries", [])
    }
    findings = []
    errors = []
    for line in report_path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        record = json.loads(line)
        if record.get("error"):
            errors.append(record["error"])
            continue
        findings.append(record)

    verified = [item for item in findings if item.get("verified")]
    unreviewed = [
        item for item in findings
        if (item.get("fingerprint"), item.get("file"), item.get("detector")) not in allowed
    ]

    print(
        "TruffleHog review: "
        f"{len(findings)} findings, {len(verified)} verified, "
        f"{len(findings) - len(unreviewed)} exact-allowlisted, "
        f"{len(unreviewed)} unreviewed."
    )
    if errors:
        print("TruffleHog report errors: " + "; ".join(errors))
    for item in unreviewed:
        print(
            "UNREVIEWED: "
            f"detector={item.get('detector')} file={item.get('file')} "
            f"commit={str(item.get('commit') or '')[:12]} "
            f"fingerprint={str(item.get('fingerprint') or '')[:12]}"
        )
    if verified or unreviewed or errors:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
