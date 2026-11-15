#!/usr/bin/env python3
"""Fail-closed validation for the Avenize pull-request change contract.

Reads the pull_request body from GitHub's event JSON. This gate validates
that impact, risk, compatibility, security, verification and recovery are
addressed; it does not approve a change or authorize production operations.
"""
from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

REQUIRED_SECTIONS = (
    "Summary",
    "Change classification",
    "Scope and impact",
    "Customer experience protection",
    "Data and compatibility",
    "Security and privacy",
    "Verification performed",
    "Rollout and recovery",
    "Remaining risks, exceptions and blockers",
)
SECTION_RE = re.compile(r"^##\s+(.+?)\s*$", re.MULTILINE)
COMMENT_RE = re.compile(r"<!--.*?-->", re.DOTALL)
PLACEHOLDER_RE = re.compile(
    r"(?i)^(?:[-*]\s*)?(?:TBD|TODO|TBC|PLACEHOLDER|INSERT HERE|FILL THIS IN|N/?A)\.?$"
)
STATUS_RE = r"(?:PASS|FAIL|BLOCKED|NOT RUN|UNKNOWN|NOT APPLICABLE)"


def sections(body: str) -> dict[str, list[str]]:
    matches = list(SECTION_RE.finditer(body))
    result: dict[str, list[str]] = {}
    for index, match in enumerate(matches):
        end = matches[index + 1].start() if index + 1 < len(matches) else len(body)
        result.setdefault(match.group(1).strip(), []).append(body[match.end():end].strip())
    return result


def meaningful(value: str) -> str:
    cleaned = COMMENT_RE.sub("", value).strip()
    return "" if not cleaned or PLACEHOLDER_RE.fullmatch(cleaned) else cleaned


def section_text(found: dict[str, list[str]], heading: str) -> str:
    values = found.get(heading, [])
    return meaningful(values[0]) if values else ""


def validate_body(body: str) -> list[str]:
    errors: list[str] = []
    found = sections(body)

    for heading in REQUIRED_SECTIONS:
        values = found.get(heading, [])
        if not values:
            errors.append(f"missing required section: ## {heading}")
        else:
            if len(values) > 1:
                errors.append(f"duplicate required section: ## {heading}")
            if not meaningful(values[0]):
                errors.append(f"section has no substantive content: ## {heading}")

    classification = section_text(found, "Change classification")
    if classification and not re.search(r"(?im)^\s*-?\s*Risk tier:\s*R[0-3]\b", classification):
        errors.append("Change classification must state Risk tier: R0, R1, R2 or R3.")

    for field in ("Accountable owner:", "Implementing author/agent:"):
        match = re.search(
            rf"(?im)^[ \t]*-?[ \t]*{re.escape(field)}[ \t]*(.+?)\s*$",
            classification,
        ) if classification else None
        if not match or PLACEHOLDER_RE.fullmatch(match.group(1).strip()):
            errors.append(f"Change classification must provide a real value for {field}.")

    verification = section_text(found, "Verification performed")
    bullet_status = re.compile(
        rf"^\s*[-*]\s*[^:|]+:\s*{STATUS_RE}\b(?:\s*[-—:]\s*.*)?$",
        re.IGNORECASE,
    )
    table_status = re.compile(
        rf"^\s*\|[^|]*\|[^|]*\|[^|]*\|\s*{STATUS_RE}\s*\|",
        re.IGNORECASE,
    )
    verification_rows = [
        line for line in verification.splitlines()
        if bullet_status.search(line) or table_status.search(line)
    ]
    if verification and not verification_rows:
        errors.append("Verification performed must include at least one evidence row with an explicit status (PASS/FAIL/BLOCKED/NOT RUN/UNKNOWN/NOT APPLICABLE).")

    recovery = section_text(found, "Rollout and recovery")
    if recovery and not re.search(r"(?i)\b(rollback|forward.recover|not applicable|not required)\b", recovery):
        errors.append("Rollout and recovery must describe rollback/forward recovery or explicitly state why it is not applicable.")

    return errors


def main() -> int:
    event_path = os.environ.get("GITHUB_EVENT_PATH")
    if not event_path:
        print("BLOCKED: GITHUB_EVENT_PATH is not set; run this gate in a pull_request workflow.", file=sys.stderr)
        return 2
    try:
        event = json.loads(Path(event_path).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"BLOCKED: cannot read GitHub event payload: {exc}", file=sys.stderr)
        return 2

    pull_request = event.get("pull_request")
    if not isinstance(pull_request, dict):
        print("BLOCKED: event payload does not contain pull_request.", file=sys.stderr)
        return 2
    body = pull_request.get("body") or ""
    errors = validate_body(body)
    if errors:
        print("AVENIZE CHANGE CONTRACT: FAIL")
        for error in errors:
            print(f"- {error}")
        print("Update the PR body using .github/PULL_REQUEST_TEMPLATE.md. Do not mark missing evidence as PASS.")
        return 1

    print("AVENIZE CHANGE CONTRACT: PASS")
    print("Required impact, compatibility, security, verification and recovery sections are present.")
    print("This is a completeness check, not release approval or production authorization.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
