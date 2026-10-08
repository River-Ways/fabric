#!/usr/bin/env python3
"""Fail if a CI test command can never discover its test file.

A workflow that runs `npm run test:unit -- some/file.test.ts` looks like a gate
but proves nothing when the runner's config excludes that path: vitest exits
with "No test files found" and the file never executes. This gate cross-checks
every explicit test path named in .github/workflows against the vitest include
patterns, so a suite cannot be silently orphaned.

Exit 1 on any orphaned path or config mismatch.
"""
from __future__ import annotations

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
WORKFLOWS = ROOT / ".github" / "workflows"
VITEST_CONFIG = ROOT / "vitest.config.ts"

# Directories whose specs belong to Playwright and are therefore excluded from
# the vitest run on purpose.
PLAYWRIGHT_DIRS = ("tests/ux/", "tests/e2e/", "tests/database/")

TEST_PATH_RE = re.compile(
    r"npm run test:unit\s+--\s+(?P<path>[A-Za-z0-9_./-]+\.(?:test|spec)\.tsx?)"
)


def vitest_include_patterns() -> list[str]:
    text = VITEST_CONFIG.read_text(encoding="utf-8")
    match = re.search(r"include:\s*\[(?P<body>[^\]]*)\]", text)
    if not match:
        return []
    return re.findall(r"'([^']+)'", match.group("body"))


def expand_braces(pattern: str) -> list[str]:
    """Expand `{a,b}` alternatives, e.g. `*.{test,spec}` -> [`*.test`, `*.spec`]."""
    match = re.search(r"\{([^{}]*)\}", pattern)
    if not match:
        return [pattern]
    out: list[str] = []
    for option in match.group(1).split(","):
        out.extend(expand_braces(pattern[: match.start()] + option + pattern[match.end() :]))
    return out


def glob_to_regex(pattern: str) -> re.Pattern[str]:
    """Translate a vitest glob into a regex. `**` crosses directories, `*` does not."""
    out = []
    i = 0
    while i < len(pattern):
        if pattern.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif pattern.startswith("**", i):
            out.append(".*")
            i += 2
        elif pattern[i] == "*":
            out.append("[^/]*")
            i += 1
        elif pattern[i] == "?":
            out.append("[^/]")
            i += 1
        else:
            out.append(re.escape(pattern[i]))
            i += 1
    return re.compile("^" + "".join(out) + "$")


def main() -> int:
    if not WORKFLOWS.is_dir():
        print("SKIP: no .github/workflows directory")
        return 0

    patterns = [
        glob_to_regex(expanded)
        for raw in vitest_include_patterns()
        for expanded in expand_braces(raw)
    ]
    if not patterns:
        print("FAIL: could not read include patterns from vitest.config.ts")
        return 1

    failures: list[str] = []
    checked = 0

    for wf in sorted(WORKFLOWS.glob("*.yml")):
        text = wf.read_text(encoding="utf-8")
        for match in TEST_PATH_RE.finditer(text):
            path = match.group("path")
            checked += 1
            if not (ROOT / path).exists():
                failures.append(f"{wf.name}: {path} does not exist")
                continue
            if any(path.startswith(d) for d in PLAYWRIGHT_DIRS):
                continue  # Playwright-owned; not expected to match vitest
            if not any(p.match(path) for p in patterns):
                failures.append(
                    f"{wf.name}: {path} is excluded by vitest.config.ts include "
                    f"patterns {vitest_include_patterns()} — the job would find no "
                    f"test files and exit 1 without running anything"
                )

    if failures:
        print("FAIL: CI test commands that cannot discover their test file")
        for f in failures:
            print("  -", f)
        return 1

    print(f"OK: {checked} explicit CI test path(s) are discoverable by vitest")
    return 0


if __name__ == "__main__":
    sys.exit(main())
