#!/usr/bin/env python3
"""Fail MobSF source scans on unreviewed ERROR/CRITICAL findings.

The scanner's Android task-hijacking heuristic does not read Gradle's
resolved targetSdkVersion. A singleTask launcher is safe from the legacy
pre-28 task-affinity issue when the app targets a modern SDK and explicitly
uses an empty taskAffinity. That one finding is accepted only when both
conditions are verified from the checked-in Android build inputs.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def task_hijacking_is_mitigated() -> tuple[bool, str]:
    manifest_path = ROOT / "android/app/src/main/AndroidManifest.xml"
    gradle_path = ROOT / "android/variables.gradle"
    if not manifest_path.exists() or not gradle_path.exists():
        return False, "Android manifest or Gradle SDK configuration is missing"

    manifest = manifest_path.read_text(encoding="utf-8")
    gradle = gradle_path.read_text(encoding="utf-8")
    match = re.search(r"targetSdkVersion\s*=\s*(\d+)", gradle)
    target_sdk = int(match.group(1)) if match else 0
    affinity_is_empty = bool(re.search(r'android:taskAffinity\s*=\s*""', manifest))
    single_task = bool(re.search(r'android:launchMode\s*=\s*"singleTask"', manifest))

    safe = target_sdk >= 28 and affinity_is_empty and single_task
    return safe, f"targetSdkVersion={target_sdk}, empty taskAffinity={affinity_is_empty}, singleTask={single_task}"


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: check_mobsf_report.py <mobsfscan-report.json>", file=sys.stderr)
        return 2

    report_path = Path(sys.argv[1])
    if not report_path.is_file():
        print(f"MobSF report missing: {report_path}", file=sys.stderr)
        return 2

    try:
        report = json.loads(report_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"Unable to read MobSF report: {exc}", file=sys.stderr)
        return 2

    findings = report.get("findings", [])
    if isinstance(findings, dict):
        findings = list(findings.values())
    if not isinstance(findings, list):
        print("MobSF report has an unexpected findings structure", file=sys.stderr)
        return 2

    blockers: list[str] = []
    warnings = 0
    reviewed = 0

    for finding in findings:
        if not isinstance(finding, dict):
            continue
        severity = str(finding.get("severity", "INFO")).upper()
        rule_id = str(finding.get("rule_id") or finding.get("id") or "")
        title = str(finding.get("title") or rule_id or "Untitled finding")
        files = finding.get("files") or []
        file_names = []
        if isinstance(files, list):
            for item in files:
                if isinstance(item, dict):
                    file_names.append(str(item.get("file_path") or item.get("file") or ""))
                else:
                    file_names.append(str(item))
        file_label = ", ".join(x for x in file_names if x) or "path not supplied"

        if "task_hijacking" in rule_id.lower() or "task hijacking" in title.lower():
            safe, evidence = task_hijacking_is_mitigated()
            if safe:
                reviewed += 1
                print(f"REVIEWED Android task-hijacking heuristic: {evidence}; {file_label}")
                continue

        if severity in {"ERROR", "CRITICAL"}:
            blockers.append(f"{severity}: {title} ({rule_id}) — {file_label}")
        elif severity == "WARNING":
            warnings += 1
            print(f"WARNING: {title} ({rule_id}) — {file_label}")

    if blockers:
        print(f"MobSF security scan blocked by {len(blockers)} unreviewed ERROR/CRITICAL finding(s):", file=sys.stderr)
        for blocker in blockers:
            print(f" - {blocker}", file=sys.stderr)
        return 1

    print(
        f"MobSF source security scan passed: {len(findings)} findings reviewed, "
        f"{reviewed} evidence-backed Android heuristic(s) accepted, "
        f"{warnings} non-blocking warning(s)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
