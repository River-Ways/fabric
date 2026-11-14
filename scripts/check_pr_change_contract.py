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


def sections(body: str) -> dict[str, str]:
    matches = list(SECTION_RE.finditer(body))
    result: dict[str, str] = {}
    for index, match in enumerate(matches):
        end = matches[index + 1].start() if index + 1 < len(matches) else len(body)
        result[match.group(1).strip()] = body[match.end():end].strip()
    return result


def meaningful(value: str) -> str:
    return COMMENT_RE.sub("", value).strip()


def validate_body(body: str) -> list[str]:
    errors: list[str] = []
    found = sections(body)

    for heading in REQUIRED_SECTIONS:
        if heading not in found:
            errors.append(f"missing required section: ## {heading}")
        elif not meaningful(found[heading]):
            errors.append(f"section has no substantive content: ## {heading}")

    classification = meaningful(found.get("Change classification", ""))
    if classification and not re.search(r"(?im)^\s*-?\s*Risk tier:\s*R[0-3]\b", classification):
        errors.append("Change classification must state Risk tier: R0, R1, R2 or R3.")

    for field in ("Accountable owner:", "Implementing author/agent:"):
        if classification and not re.search(
            rf"(?im)^[ \t]*-?[ \t]*{re.escape(field)}[ \t]*\S.*$",
            classification,
        ):
            errors.append(f"Change classification must provide {field}.")

    verification = meaningful(found.get("Verification performed", ""))
    verification_rows = [
        line for line in verification.splitlines()
        if re.search(r"(?i)\b(PASS|FAIL|BLOCKED|NOT RUN|UNKNOWN|NOT APPLICABLE)\b", line)
        and not re.search(r"(?i)\b(Result|status)\b", line)
        and not re.match(r"^\s*\|?\s*:?-{3,}", line)
    ]
    if verification and not verification_rows:
        errors.append("Verification performed must include at least one evidence row with an explicit status (PASS/FAIL/BLOCKED/NOT RUN/UNKNOWN/NOT APPLICABLE).")

    recovery = meaningful(found.get("Rollout and recovery", ""))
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
