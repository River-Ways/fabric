#!/usr/bin/env python3
"""Emit a secret-safe TruffleHog report for manual false-positive review."""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path


def sanitize(record: dict) -> dict:
    metadata = record.get("SourceMetadata") or {}
    data = metadata.get("Data") or {}
    git = data.get("Git") or {}
    raw_value = record.get("RawV2") or record.get("Raw") or ""
    fingerprint = (
        record.get("Fingerprint")
        or record.get("RawV2Fingerprint")
        or (hashlib.sha256(str(raw_value).encode("utf-8")).hexdigest() if raw_value else None)
    )
    return {
        "detector": record.get("DetectorName") or record.get("DetectorType"),
        "detector_type": record.get("DetectorType"),
        "verified": bool(record.get("Verified")),
        "file": git.get("file"),
        "commit": git.get("commit"),
        "line": git.get("line"),
        "fingerprint": fingerprint,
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
