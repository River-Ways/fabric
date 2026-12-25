#!/usr/bin/env python3
"""Fail closed when SQL migrations are outside the directories migration tooling reads.

The sole pre-existing root-level approval migration is pinned in code pending the
owner's placement decision. The JSON baseline is evidence, not an authorization
source: changing it cannot approve another stray SQL file.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys

ALLOWED_DIRS = (
    os.path.join("supabase", "migrations"),
    os.path.join("supabase", "tests"),
    os.path.join("tests", "database"),
)

DEFAULT_BASELINE = os.path.join("scripts", "migration_location_baseline.json")

# This is the only reviewed legacy exception. Adding or changing an exception
# requires a code-reviewed change here; the JSON file cannot grant permission.
APPROVED_KNOWN_STRAY_MIGRATIONS = (
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_business_scope.sql",
)

# Content pin for each reviewed exception. Pinning only the path would let the
# file's bytes change freely, which is the same dead control this guard exists
# to catch. An exception without a pin here is refused, not trusted.
APPROVED_KNOWN_STRAY_SHA256 = {
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_business_scope.sql": (
        "9d589c53943c83f3a98e5d20ca1d2d250c299f984ff442f585086d4d8b53a742"
    ),
}

# Directories that never contain repository migrations: dependency trees and
# generated output. Skipped so the scan stays cheap and deterministic.
SKIP_DIR_NAMES = {
    ".git",
    "node_modules",
    "dist",
    "build",
    "coverage",
    ".venv",
    "__pycache__",
    "target",
    ".next",
    ".turbo",
}


def _is_sql_file(name: str) -> bool:
    return name.lower().endswith(".sql")


def find_stray_sql(root: str) -> list[str]:
    """Return repo-relative SQL files no consumer's non-recursive glob reads.

    The migration and fixture consumers use top-level *.sql globs. A SQL
    file in a nested subdirectory is therefore stray even when that subdirectory
    is below an otherwise allowed parent. Extensions must also be lowercase.
    """
    allowed = {os.path.normpath(os.path.join(root, d)) for d in ALLOWED_DIRS}
    stray: list[str] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIR_NAMES]
        here = os.path.normpath(dirpath)
        inside_allowed = here in allowed
        for name in filenames:
            if not _is_sql_file(name):
                continue
            if not inside_allowed or not name.endswith(".sql"):
                stray.append(os.path.relpath(os.path.join(here, name), root))
    return sorted(stray)


class BaselineError(Exception):
    """Raised when the pinned exception evidence cannot be trusted."""


def load_baseline(path: str) -> list[str]:
    """Load evidence only when it exactly matches the code-reviewed allowlist."""
    if not os.path.exists(path):
        raise BaselineError(
            f"baseline {path} is missing; the pinned allowlist must be present"
        )
    try:
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
    except (OSError, json.JSONDecodeError) as exc:
        raise BaselineError(f"baseline {path} is not valid JSON: {exc}") from exc

    entries = data.get("known_stray_migrations") if isinstance(data, dict) else None
    if not isinstance(entries, list) or any(not isinstance(x, str) for x in entries):
        raise BaselineError(
            f"baseline {path} must have a known_stray_migrations list of strings."
        )

    approved = list(APPROVED_KNOWN_STRAY_MIGRATIONS)
    if entries != approved:
        raise BaselineError(
            "baseline known_stray_migrations must exactly match the code-reviewed "
            "allowlist; baseline edits cannot authorize or replace stray SQL files"
        )
    return entries


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Fail closed on migrations outside supabase/migrations/."
    )
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    parser.add_argument("--root", default=root, help="repository root to scan")
    parser.add_argument(
        "--baseline",
        default=os.path.join(root, DEFAULT_BASELINE),
        help="evidence file; entries must match the pinned code allowlist",
    )
    args = parser.parse_args(argv)

    scan_root = os.path.abspath(args.root)
    stray = find_stray_sql(scan_root)
    try:
        baseline = load_baseline(args.baseline)
    except BaselineError as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1

    stale_baseline = [path for path in baseline if path not in stray]
    new_stray = [path for path in stray if path not in baseline]

    for path in baseline:
        if path not in stray:
            continue
        expected = APPROVED_KNOWN_STRAY_SHA256.get(path)
        if expected is None:
            print(
                f"FAIL: pinned exception {path} has no reviewed content hash in code.",
                file=sys.stderr,
            )
            return 1
        with open(os.path.join(scan_root, path), "rb") as fh:
            actual = hashlib.sha256(fh.read()).hexdigest()
        if actual != expected:
            print(
                f"FAIL: pinned exception {path} content changed "
                f"(sha256 {actual} != reviewed {expected}).",
                file=sys.stderr,
            )
            print(
                "A pinned stray file is tolerated only at its reviewed content. "
                "Re-review the change and update the pin in code deliberately, "
                "or move the file into supabase/migrations/.",
                file=sys.stderr,
            )
            return 1

    if stray:
        print("NOTE: known stray *.sql file(s) outside an allowed directory:", file=sys.stderr)
        for path in stray:
            tag = "pinned" if path in baseline else "NEW"
            print(f"  - [{tag}] {path}", file=sys.stderr)

    if stale_baseline:
        print("FAIL: pinned allowlist path is no longer a stray file:", file=sys.stderr)
        for path in stale_baseline:
            print(f"  - {path}", file=sys.stderr)
        return 1

    if new_stray:
        print("FAIL: NEW *.sql file(s) outside an allowed migration directory:", file=sys.stderr)
        for path in new_stray:
            print(f"  - {path}", file=sys.stderr)
        print(
            "\nA migration outside supabase/migrations/ is never applied by migration tooling. "
            "Move it into supabase/migrations/ with the intended dependency order, or remove it. "
            "Do not edit the JSON baseline to silence this check.",
            file=sys.stderr,
        )
        return 1

    print(
        "OK (with pinned exception): no NEW stray migrations. "
        "The existing root-level approval migration still requires an owner placement decision.",
        file=sys.stderr,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
