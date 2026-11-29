#!/usr/bin/env python3
"""Repair forward-dependency replay failures the guard transformer cannot see.

These are not idempotency defects in a single file. Each is caused by a LATER
migration re-declaring an object defined EARLIER:

  * CREATE OR REPLACE FUNCTION cannot change a parameter's DEFAULT, so the
    earlier file aborts when it is replayed after the later one ran.
  * COMMENT ON FUNCTION without an argument list becomes ambiguous once a
    second overload of the same name exists.

Neither can be fixed by adding an IF NOT EXISTS guard, and both are invisible on
a first application (the later file has not run yet). The repairs below are
semantically neutral: they qualify the comment with the intended signature and
drop the old overload before recreating it. Run AFTER guard_migrations.py.

Usage: python3 scripts/fix_replay_forward_deps.py [repo_root]
"""
from __future__ import annotations

import pathlib
import sys

# (relative path, original text, replacement text)
PATCHES = [
    (
        "supabase/migrations/017_requisitions_approvals.sql",
        "-- Deny requisition\nCREATE OR REPLACE FUNCTION deny_requisition(",
        "-- Deny requisition\n"
        "-- 20261008211000 re-declares this with the same signature but no default\n"
        "-- on p_denial_reason. CREATE OR REPLACE cannot remove a default, so the\n"
        "-- function must be dropped before it is recreated on replay.\n"
        "DROP FUNCTION IF EXISTS deny_requisition(UUID, TEXT, TEXT);\n"
        "CREATE OR REPLACE FUNCTION deny_requisition(",
    ),
    (
        "supabase/migrations/055_timesheets_approval_cycle.sql",
        "-- Approve / reject a timesheet (called by the approval action handler).\n"
        "CREATE OR REPLACE FUNCTION decide_timesheet(",
        "-- Approve / reject a timesheet (called by the approval action handler).\n"
        "-- 20261008212000 re-declares this with a DEFAULT on p_approver_id.\n"
        "-- CREATE OR REPLACE cannot add a default, so drop the overload first.\n"
        "DROP FUNCTION IF EXISTS decide_timesheet(UUID, TEXT, UUID, TEXT);\n"
        "CREATE OR REPLACE FUNCTION decide_timesheet(",
    ),
    (
        "supabase/migrations/086_metric_registry_and_engine.sql",
        "COMMENT ON FUNCTION refresh_business_metrics IS",
        "COMMENT ON FUNCTION refresh_business_metrics(UUID) IS",
    ),
    (
        "supabase/migrations/20260818260000_profitability_decomposition.sql",
        "COMMENT ON FUNCTION profitability_leakage IS",
        "COMMENT ON FUNCTION profitability_leakage(UUID, DATE, DATE) IS",
    ),
    (
        "supabase/migrations/20260818260000_profitability_decomposition.sql",
        "COMMENT ON FUNCTION pricing_opportunities IS",
        "COMMENT ON FUNCTION pricing_opportunities(UUID, DATE, DATE) IS",
    ),
]


def main() -> int:
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    applied = 0
    for rel, old, new in PATCHES:
        path = root / rel
        if not path.exists():
            print(f"SKIP (absent) {rel}")
            continue
        text = path.read_text()
        if new in text:
            print(f"already applied {rel}")
            continue
        if old not in text:
            print(f"WARN pattern not found {rel}")
            continue
        path.write_text(text.replace(old, new, 1))
        applied += 1
        print(f"applied {rel}")
    print(f"forward-dependency repairs applied: {applied}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
