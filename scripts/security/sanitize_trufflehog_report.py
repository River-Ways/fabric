#!/usr/bin/env python3
"""Emit a secret-safe TruffleHog report for manual false-positive review."""
from __future__ import annotations

import json
import sys
from pathlib import Path


def sanitize(record: dict) -> dict:
    metadata = record.get("SourceMetadata") or {}
    data = metadata.get("Data") or {}
    git = data.get("Git") or {}
    return {
        "detector": record.get("DetectorName") or record.get("DetectorType"),
        "detector_type": record.get("DetectorType"),
        "verified": bool(record.get("Verified")),
        "file": git.get("file"),
        "commit": git.get("commit"),
        "line": git.get("line"),
        "fingerprint": record.get("Fingerprint") or record.get("RawV2Fingerprint"),
    }


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: sanitize_trufflehog_report.py REPORT.jsonl", file=sys.stderr)
        return 2
    source = Path(sys.argv[1])
    if not source.exists():
        print(json.dumps({"error": "TruffleHog report file was not produced"}))
        return 0
    for line in source.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            print(json.dumps({"error": "A TruffleHog output line was not valid JSON"}))
            continue
        print(json.dumps(sanitize(record), sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
