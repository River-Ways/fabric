#!/usr/bin/env python3
"""Fail on verified or unallowlisted TruffleHog findings.

Only exact, reviewed historical fixtures may be allowlisted. Fingerprints bind
commit, path, line, detector, and a SHA-256 digest of the detected literal.
Raw credential-shaped values are never written to the allowlist or log output.
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: filter_trufflehog_report.py REPORT.jsonl ALLOWLIST.json", file=sys.stderr)
        return 2

    report_path, allowlist_path = map(Path, sys.argv[1:])
    allowlist = json.loads(allowlist_path.read_text(encoding="utf-8"))
    allowed = {
        (
            entry["commit"],
            entry["file"],
            int(entry["line"]),
            entry["detector"],
            entry["raw_sha256"],
        )
        for entry in allowlist.get("entries", [])
    }

    findings = 0
    allowed_count = 0
    failures: list[str] = []
    for line_number, raw_line in enumerate(report_path.read_text(encoding="utf-8").splitlines(), 1):
        if not raw_line.strip():
            continue
        try:
            finding = json.loads(raw_line)
            git = finding["SourceMetadata"]["Data"]["Git"]
            raw_secret = finding["Raw"]
            fingerprint = (
                git["commit"],
                git["file"],
                int(git["line"]),
                finding["DetectorName"],
                hashlib.sha256(raw_secret.encode("utf-8")).hexdigest(),
            )
        except (KeyError, TypeError, ValueError, json.JSONDecodeError) as error:
            failures.append(f"report line {line_number}: malformed finding ({type(error).__name__})")
            continue

        findings += 1
        location = f'{git["file"]}:{git["line"]} ({git["commit"][:12]})'
        if finding.get("Verified") is True:
            failures.append(f"{location}: VERIFIED secret detected")
        elif fingerprint in allowed:
            allowed_count += 1
        else:
            failures.append(f'{location}: unallowlisted {finding["DetectorName"]} finding')

    if failures:
        for failure in failures:
            print(f"FAIL: {failure}")
        print(f"TruffleHog: {findings} findings, {allowed_count} exact historical fixtures allowed, {len(failures)} blocking")
        return 1

    print(f"PASS: {findings} TruffleHog findings; {allowed_count} exact historical placeholder fixtures matched; 0 verified or unallowlisted findings")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
