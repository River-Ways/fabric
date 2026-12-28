#!/usr/bin/env python3
"""Fail-closed policy for the one intentionally exported Android launcher."""

from __future__ import annotations

import sys
import defusedxml.ElementTree as ET
from defusedxml.common import DefusedXmlException
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_MANIFEST = ROOT / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
ANDROID = "{http://schemas.android.com/apk/res/android}"
COMPONENT_TAGS = {"activity", "activity-alias", "service", "receiver", "provider"}
ALLOWED_DEEP_LINKS = {
    ("com.avenize.app", "auth", "/callback"),
    ("com.avenize.app", "checkout", "/return"),
}


def audit_manifest(path: Path = DEFAULT_MANIFEST) -> list[str]:
    issues: list[str] = []
    try:
        root = ET.parse(path).getroot()
    except (OSError, ET.ParseError, DefusedXmlException) as exc:
        return [f"Android manifest could not be parsed: {exc}"]

    if root.tag != "manifest":
        issues.append("Root element must be <manifest>.")

    app = root.find("application")
    if app is None:
        return ["Android manifest is missing <application>."]

    if app.get(ANDROID + "allowBackup") != "false":
        issues.append("Application backup must remain disabled.")
    if app.get(ANDROID + "debuggable") == "true":
        issues.append("Release application must not be debuggable.")
    if app.get(ANDROID + "usesCleartextTraffic") == "true":
        issues.append("Cleartext network traffic must remain disabled.")

    components = [child for child in app if child.tag in COMPONENT_TAGS]
    exported = []
    for component in components:
        value = component.get(ANDROID + "exported")
        has_intent_filter = component.find("intent-filter") is not None
        if value == "true" or (value is None and has_intent_filter):
            exported.append(component)
        if component.tag != "activity" and value != "false":
            issues.append(
                f"<{component.tag}> {component.get(ANDROID + 'name', '<unnamed>')} "
                "must explicitly set android:exported=\"false\"."
            )

    if len(exported) != 1:
        issues.append(f"Exactly one component may be exported; found {len(exported)}.")
        return issues

    launcher = exported[0]
    if launcher.tag != "activity" or launcher.get(ANDROID + "name") != ".MainActivity":
        issues.append("The only exported component must be .MainActivity.")
    if launcher.get(ANDROID + "exported") != "true":
        issues.append(".MainActivity must explicitly declare android:exported=\"true\".")
    if launcher.get(ANDROID + "launchMode") != "singleTask":
        issues.append(".MainActivity must retain singleTask launch mode.")
    if launcher.get(ANDROID + "taskAffinity") != "":
        issues.append(".MainActivity must keep an empty task affinity.")

    filters = launcher.findall("intent-filter")
    if len(filters) != 3:
        issues.append(f".MainActivity must have exactly three reviewed intent filters; found {len(filters)}.")

    observed_deep_links: set[tuple[str | None, str | None, str | None]] = set()
    launcher_filter_count = 0
    for intent_filter in filters:
        actions = {item.get(ANDROID + "name") for item in intent_filter.findall("action")}
        categories = {item.get(ANDROID + "name") for item in intent_filter.findall("category")}
        data = intent_filter.findall("data")

        if actions == {"android.intent.action.MAIN"}:
            launcher_filter_count += 1
            if categories != {"android.intent.category.LAUNCHER"} or data:
                issues.append("MAIN launcher filter must contain only the LAUNCHER category and no data URI.")
            continue

        if actions == {"android.intent.action.VIEW"}:
            if categories != {
                "android.intent.category.DEFAULT",
                "android.intent.category.BROWSABLE",
            }:
                issues.append("VIEW deep-link filters must contain only DEFAULT and BROWSABLE categories.")
            if len(data) != 1:
                issues.append("Each VIEW filter must contain exactly one explicit <data> element.")
                continue
            item = data[0]
            allowed_data_attributes = {
                ANDROID + "scheme",
                ANDROID + "host",
                ANDROID + "pathPrefix",
            }
            if set(item.attrib) != allowed_data_attributes:
                issues.append("Deep-link <data> elements may contain only explicit scheme, host, and pathPrefix attributes.")
            observed_deep_links.add((
                item.get(ANDROID + "scheme"),
                item.get(ANDROID + "host"),
                item.get(ANDROID + "pathPrefix"),
            ))
            continue

        issues.append(f"Unexpected exported activity action set: {sorted(str(x) for x in actions)}.")

    if launcher_filter_count != 1:
        issues.append("Exactly one MAIN/LAUNCHER filter is required.")
    if observed_deep_links != ALLOWED_DEEP_LINKS:
        issues.append(
            "Deep links must be limited to com.avenize.app://auth/callback "
            "and com.avenize.app://checkout/return."
        )

    providers = [item for item in components if item.tag == "provider"]
    file_providers = [
        item for item in providers
        if item.get(ANDROID + "name") == "androidx.core.content.FileProvider"
    ]
    if len(file_providers) != 1:
        issues.append("Exactly one AndroidX FileProvider must be declared.")
    else:
        provider = file_providers[0]
        if provider.get(ANDROID + "exported") != "false":
            issues.append("AndroidX FileProvider must remain non-exported.")
        if provider.get(ANDROID + "grantUriPermissions") != "true":
            issues.append("AndroidX FileProvider must explicitly grant scoped URI permissions.")

    return issues


def main() -> int:
    issues = audit_manifest()
    if issues:
        for issue in issues:
            print(f"FAIL: {issue}")
        return 1
    print("PASS: only the reviewed launcher is exported; deep links and FileProvider boundaries are constrained.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
