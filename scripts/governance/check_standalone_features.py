#!/usr/bin/env python3
"""Validate the Avenize standalone-feature definition of done.

The validator is intentionally strict about registry structure and intentionally
honest about product maturity: partial/missing/blocked capabilities remain
non-green. It never infers completeness from source code alone.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "governance" / "standalone-feature-registry.json"
STANDARD = ROOT / "governance" / "AVENIZE-STANDALONE-FEATURE-STANDARD.md"

STATUSES = {"verified", "partial", "missing", "blocked", "not_applicable"}
TIERS = {"Essential", "Professional", "Advanced", "Avenize Intelligence"}
REQUIRED_FIELDS = {"id", "domain", "route", "mini_products", "status", "required_capabilities", "next_actions"}


def fail(message: str) -> int:
    print(f"STANDALONE FEATURE GATE: FAIL — {message}")
    return 1


def main() -> int:
    if not STANDARD.exists():
        return fail("governing standard is missing")
    try:
        data = json.loads(REGISTRY.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return fail(f"registry cannot be read: {exc}")

    if data.get("version") != 1:
        return fail("unsupported registry version")
    if data.get("standard") != "governance/AVENIZE-STANDALONE-FEATURE-STANDARD.md":
        return fail("registry does not point to the governing standard")
    capabilities = data.get("capabilities")
    if not isinstance(capabilities, list) or not capabilities:
        return fail("capability catalogue is empty")
    if not set(data.get("tiers", [])) == TIERS:
        return fail("depth tiers are incomplete")

    features = data.get("features")
    if not isinstance(features, list) or not features:
        return fail("feature registry is empty")

    ids: set[str] = set()
    summary = {status: 0 for status in STATUSES}
    incomplete = 0
    errors: list[str] = []

    for feature in features:
        if not isinstance(feature, dict):
            errors.append("feature entry is not an object")
            continue
        missing_fields = sorted(REQUIRED_FIELDS - set(feature))
        feature_id = feature.get("id", "<unknown>")
        if missing_fields:
            errors.append(f"{feature_id}: missing fields {', '.join(missing_fields)}")
            continue
        if feature_id in ids:
            errors.append(f"duplicate feature id: {feature_id}")
        ids.add(feature_id)

        status = feature.get("status")
        if status not in STATUSES:
            errors.append(f"{feature_id}: invalid feature status {status!r}")
        else:
            summary[status] += 1

        mini_products = feature.get("mini_products")
        if not isinstance(mini_products, list) or not mini_products:
            errors.append(f"{feature_id}: at least one mini-product is required")

        required = feature.get("required_capabilities")
        if not isinstance(required, dict):
            errors.append(f"{feature_id}: required_capabilities must be an object")
            continue

        unknown = sorted(set(required) - set(capabilities))
        missing = sorted(set(capabilities) - set(required))
        if unknown:
            errors.append(f"{feature_id}: unknown capabilities {', '.join(unknown)}")
        if missing:
            errors.append(f"{feature_id}: missing capability records {', '.join(missing)}")

        bad_statuses = sorted({str(v) for v in required.values() if v not in STATUSES})
        if bad_statuses:
            errors.append(f"{feature_id}: invalid capability status values {', '.join(bad_statuses)}")

        if any(v in {"partial", "missing", "blocked"} for v in required.values()):
            incomplete += 1

    if errors:
        for error in errors[:30]:
            print(f" - {error}")
        return fail(f"{len(errors)} registry integrity error(s)")

    total = len(features)
    green = summary["verified"] + summary["not_applicable"]
    score = round(green * 100 / total, 1) if total else 0.0
    print("STANDALONE FEATURE GATE")
    print(f"Features: {total} | fully green: {green} | incomplete: {incomplete} | score: {score}%")
    print("Status counts: " + ", ".join(f"{k}={summary[k]}" for k in sorted(summary)))
    if incomplete:
        print("Result: TRACKED GAPS — the registry is structurally valid; incomplete features remain explicitly non-green.")
    else:
        print("Result: PASS — every registered feature is standalone-complete.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
