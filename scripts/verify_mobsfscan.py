#!/usr/bin/env python3
"""Validate MobSFscan findings against explicit Android manifest mitigations.

Only the two known task-hijacking signatures are accepted, and only while the
shipping Android target SDK and empty task affinity are both present. Any new
ERROR finding remains a hard failure.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from defusedxml import ElementTree as ET
from pathlib import Path

ANDROID = "{http://schemas.android.com/apk/res/android}"
ALLOWED_TASK_RULES = {"android_task_hijacking1", "android_task_hijacking2"}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", default="security-artifacts/mobsfscan.json")
    parser.add_argument("--manifest", default="android/app/src/main/AndroidManifest.xml")
    parser.add_argument("--gradle", default="android/app/build.gradle")
    args = parser.parse_args()

    report_path = Path(args.report)
    if not report_path.is_file():
        print(f"FAIL MobSFscan report missing: {report_path}", file=sys.stderr)
        return 2
    report = json.loads(report_path.read_text(encoding="utf-8"))
    if report.get("errors"):
        print("FAIL MobSFscan reported scanner execution errors", file=sys.stderr)
        return 2

    manifest_path, gradle_path = Path(args.manifest), Path(args.gradle)
    if not manifest_path.is_file() or not gradle_path.is_file():
        print("FAIL Android manifest or Gradle config missing", file=sys.stderr)
        return 2

    manifest = ET.parse(manifest_path).getroot()
    gradle = gradle_path.read_text(encoding="utf-8")
    sdk_match = re.search(r"targetSdkVersion\s+(\d+)", gradle)
    target_sdk = int(sdk_match.group(1)) if sdk_match else 0
    app = manifest.find("application")
    activities = list(app.findall("activity")) if app is not None else []
    mitigated = (
        target_sdk >= 29
        and any(
            activity.get(ANDROID + "taskAffinity") == ""
            and activity.get(ANDROID + "launchMode") == "singleTask"
            for activity in activities
        )
    )

    results = report.get("results", {})
    errors: list[str] = []
    accepted = 0
    for rule_id, finding in results.items():
        severity = str(finding.get("metadata", {}).get("severity", "")).upper()
        if severity != "ERROR":
            continue
        files = finding.get("files", [])
        manifest_only = bool(files) and all(
            item.get("file_path") == "android/app/src/main/AndroidManifest.xml"
            for item in files
        )
        if rule_id in ALLOWED_TASK_RULES and manifest_only and mitigated:
            accepted += 1
            print(
                f"MITIGATED {rule_id}: targetSdkVersion={target_sdk} and "
                "taskAffinity=\"\" are both present in the shipping Android config"
            )
        else:
            errors.append(rule_id)

    if errors:
        print("FAIL unmitigated MobSFscan ERROR findings: " + ", ".join(errors), file=sys.stderr)
        return 1
    print(f"PASS MobSFscan: {accepted} documented Android task-hijacking signatures mitigated; no unmitigated ERROR findings")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
