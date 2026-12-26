#!/usr/bin/env python3
"""Fail-closed review gate for redacted TruffleHog JSONL output."""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any


def finding_key(item: dict[str, Any], *, from_report: bool) -> tuple[str, str, str, str, int]:
    if from_report:
        metadata = item.get("SourceMetadata", {})
        git = metadata.get("Data", {}).get("Git", {})
        detector_name = item.get("DetectorName")
        detector_type = item.get("DetectorType")
        commit, file_path, line = git.get("commit"), git.get("file"), git.get("line")
    else:
        detector_name = item.get("detector_name")
        detector_type = item.get("detector_type")
        commit, file_path, line = item.get("commit"), item.get("file"), item.get("line")
    if not all((detector_name, detector_type is not None, commit, file_path, line is not None)):
        raise ValueError("finding is missing detector or source identity metadata")
    return str(detector_name), str(detector_type), str(commit), str(file_path), int(line)


def evaluate(records: list[dict[str, Any]], reviewed: list[dict[str, Any]]) -> tuple[bool, str]:
    try:
        allowed = {finding_key(item, from_report=False) for item in reviewed}
        unknown: set[tuple[str, str, str, str, int]] = set()
        for item in records:
            if not isinstance(item, dict):
                return False, "malformed TruffleHog record"
            verified = item.get("Verified")
            if verified is True:
                key = finding_key(item, from_report=True)
                return False, f"verified secret detected: {key[0]} at {key[3]}:{key[4]}"
            if verified is not False:
                return False, "TruffleHog record has no explicit verified/unverified status"
            unknown.add(finding_key(item, from_report=True))
        new_findings = sorted(unknown - allowed)
        if new_findings:
            first = new_findings[0]
            return False, f"{len(new_findings)} unreviewed unverified candidate(s); first: {first[0]} at {first[3]}:{first[4]}"
        return True, f"verified=0; reviewed_unverified={len(unknown)}; new_unverified=0"
    except (KeyError, TypeError, ValueError) as exc:
        return False, f"invalid scan evidence: {exc}"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", required=True)
    parser.add_argument("--allowlist", required=True)
    args = parser.parse_args()
    try:
        records = []
        report = Path(args.report)
        if report.exists():
            for line_number, line in enumerate(report.read_text(encoding="utf-8").splitlines(), 1):
                if not line.strip():
                    continue
                try:
                    records.append(json.loads(line))
                except json.JSONDecodeError as exc:
                    raise ValueError(f"invalid JSONL at line {line_number}") from exc
        inventory = json.loads(Path(args.allowlist).read_text(encoding="utf-8"))
        reviewed = inventory["reviewed_findings"]
        if not isinstance(reviewed, list):
            raise ValueError("reviewed_findings must be an array")
        for item in reviewed:
            if not isinstance(item, dict) or not str(item.get("reason", "")).strip():
                raise ValueError("every reviewed candidate must include a rationale")
        passed, message = evaluate(records, reviewed)
    except (OSError, KeyError, TypeError, ValueError, json.JSONDecodeError) as exc:
        print(f"FAIL TruffleHog evidence review: {exc}", file=sys.stderr)
        return 2
    print(("PASS " if passed else "FAIL ") + "TruffleHog evidence review: " + message)
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
