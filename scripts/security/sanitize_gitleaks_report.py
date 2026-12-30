#!/usr/bin/env python3
"""Emit secret-safe Gitleaks metadata for review; never print match or secret values."""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path


def sanitize(record: dict) -> dict:
    raw = record.get("Secret") or record.get("Match") or ""
    fingerprint = record.get("Fingerprint") or hashlib.sha256(str(raw).encode("utf-8")).hexdigest()
    return {
        "rule_id": record.get("RuleID"),
        "file": record.get("File"),
        "commit": record.get("Commit"),
        "line": record.get("StartLine"),
        "fingerprint": fingerprint,
    }


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: sanitize_gitleaks_report.py REPORT.json", file=sys.stderr)
        return 2
    source = Path(sys.argv[1])
    if not source.exists():
        print(json.dumps({"error": "Gitleaks report file was not produced"}))
        return 0
    try:
        records = json.loads(source.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        print(json.dumps({"error": "Gitleaks report was unreadable or invalid JSON"}))
        return 0
    if not isinstance(records, list):
        print(json.dumps({"error": "Gitleaks report did not contain a JSON array"}))
        return 0
    for record in records:
        if not isinstance(record, dict):
            print(json.dumps({"error": "Gitleaks report contained an invalid finding"}))
            continue
        print(json.dumps(sanitize(record), sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
