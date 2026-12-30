#!/usr/bin/env python3
"""Resolve a single unambiguous active business for production E2E probes."""
from __future__ import annotations

import json
import sys
from typing import Any


def resolve_active_business_id(rows: Any, user_id: str) -> str:
    """Return OK:<business_id>, NONE, or AMBIGUOUS; malformed input is INVALID."""
    if not isinstance(rows, list) or not user_id:
        return "INVALID"

    business_ids = {
        row["business_id"]
        for row in rows
        if isinstance(row, dict)
        and row.get("user_id") == user_id
        and (row.get("active") is True or row.get("is_active") is True)
        and isinstance(row.get("business_id"), str)
        and bool(row["business_id"])
    }
    if len(business_ids) == 1:
        return "OK:" + next(iter(business_ids))
    if len(business_ids) > 1:
        return "AMBIGUOUS"
    return "NONE"


def main() -> int:
    if len(sys.argv) != 2:
        print("INVALID")
        return 0
    try:
        rows = json.load(sys.stdin)
    except (json.JSONDecodeError, UnicodeDecodeError):
        print("INVALID")
        return 0
    print(resolve_active_business_id(rows, sys.argv[1]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
