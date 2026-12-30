#!/usr/bin/env python3
"""Resolve one unambiguous active business from a validated membership payload."""
from __future__ import annotations

import json
import sys
from typing import Any


def resolve_active_business_id(rows: Any, user_id: str) -> str:
    """Return OK:<business_id>, NONE, or AMBIGUOUS; malformed input is INVALID."""
    if not isinstance(rows, list) or not isinstance(user_id, str) or not user_id:
        return "INVALID"

    business_ids: set[str] = set()
    for row in rows:
        if not isinstance(row, dict):
            return "INVALID"
        row_user_id = row.get("user_id")
        business_id = row.get("business_id")
        if not isinstance(row_user_id, str) or not row_user_id:
            return "INVALID"
        if not isinstance(business_id, str) or not business_id:
            return "INVALID"

        active_values = [row[key] for key in ("active", "is_active") if key in row]
        if not active_values or any(not isinstance(value, bool) for value in active_values):
            return "INVALID"
        if len(active_values) == 2 and active_values[0] is not active_values[1]:
            return "INVALID"

        if row_user_id == user_id and active_values[0] is True:
            business_ids.add(business_id)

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
