#!/usr/bin/env python3
"""Every table a reviewed migration reads must exist when the set is applied.

THE DEFECT THIS CATCHES
-----------------------
Production has `log_security_event` but not the `security_audit_log` table it
writes to. The reviewed set contained `zzzc_my_security_events.sql`, whose
SQL-language body reads that table. Postgres validates a SQL-language function
body at CREATE time, so applying the set aborted with:

    ERROR: relation "public.security_audit_log" does not exist

Measured on postgres:17 (production reports 17.6) with the production shape:
28 applied / 1 failed without the bootstrap, 30/30 with it.

WHY THE EXISTING GATES MISSED IT
--------------------------------
* `check_convergence_order_dependencies.py` compares COLUMN dependencies within
  the set. It never asks whether a table a migration reads exists at all.
* `verify_production_contract.py` compares the contract manifest, which is built
  from FRONTEND references. A backend-only table that no frontend query names is
  not in the manifest, so it cannot be reported missing.

The result is a gap between two gates: a table that is neither a column
dependency nor a contract object is unchecked, yet its absence stops the apply.

THE RULE
--------
Only `language sql` bodies are validated at CREATE time; `plpgsql` bodies resolve
names at execution. So this check inspects SQL-language functions and SQL-
language views in the reviewed set, and requires every table they read to be
either created within the set or named in PRESENT_EXTERNALLY below.

PRESENT_EXTERNALLY is a reviewed allowlist of base objects that production is
known to have (they are read by migrations that already run there). It is
deliberately small — a new entry is a decision, not a formality. Adding a table
to it asserts "production has this table"; the alternative is to add the
creating migration to the reviewed set.

Exit 0 = every SQL-language read resolves. Exit 1 = at least one does not.
Exit 2 = no valid approved snapshot, so the check is INCONCLUSIVE.

The input is `convergence_plan.approved.json` - the set that is actually
applied - and deliberately NOT planner output. Reading the planner would pass a
set the apply path would reject, because a migration can be approved without
appearing in the plan. When the approved snapshot is absent the check refuses
rather than falling back, so the blind spot cannot return silently.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"

# The set that is APPLIED is the approved snapshot, not planner output.
# `apply_convergence_plan.sh` -> `validate_convergence_plan.py` reads
# `convergence_plan.approved.json`; planner output (`convergence_plan.json`) is
# inert until a separate approval pins it. This checker must read the SAME file
# as the apply path, or a migration that is approved-but-not-planned is applied
# to production while never being coverage-checked - which is exactly the
# `security_audit_log` failure this check exists to catch.
#
# If the approved snapshot is absent, the check is INCONCLUSIVE, not "safe":
# falling back to planner output would reintroduce the blind spot silently.
APPROVED = Path(os.environ.get(
    "APPROVED_FILE",
    str(ROOT / "supabase" / "contract" / "convergence_plan.approved.json"),
))

# Base objects production already has. Each is read by a migration that runs
# there today, so its presence is established rather than assumed.
#
#   staff                - migration 001; the frontend probe returns 401 (present)
#   businesses           - migration 001
#   organizations        - org hierarchy migration
#   get_current_staff    - migration 001; the canonical RLS helper
#   information_schema   - a system catalog
#
# `export_authority_for_user` is defined in the same file that reads it and is
# not an external object at all; it is excluded structurally, not by listing.
PRESENT_EXTERNALLY = {
    "staff",
    "businesses",
    "organizations",
    "get_current_staff",
    "information_schema",
    "pg_catalog",
    "auth",
}

READ_PATTERNS = (
    r"\bfrom\s+(?:public\.)?([a-z_][a-z0-9_]*)",
    r"\bjoin\s+(?:public\.)?([a-z_][a-z0-9_]*)",
    r"\binsert\s+into\s+(?:public\.)?([a-z_][a-z0-9_]*)",
    r"\bupdate\s+(?:public\.)?([a-z_][a-z0-9_]*)",
)

SQL_KEYWORDS = {
    "select", "where", "set", "values", "dual", "only", "lateral", "unnest",
    "using", "by", "as", "for", "if", "exists", "and", "or", "not", "null",
    "true", "false", "case", "when", "then", "else", "end", "on", "of", "to",
    "this", "the", "new", "old", "array", "s",
}


def strip_comments(sql: str) -> str:
    sql = re.sub(r"/\*.*?\*/", "", sql, flags=re.S)
    return re.sub(r"--[^\n]*", "", sql)


def split_statements(sql: str) -> list[str]:
    """Split on top-level ';', treating $$-quoted bodies as opaque."""
    out: list[str] = []
    buf: list[str] = []
    i, n, tag = 0, len(sql), None
    while i < n:
        if tag is None:
            m = re.match(r"\$([a-z_]*)\$", sql[i:])
            if m:
                tag = m.group(0)
                buf.append(tag)
                i += len(tag)
                continue
            if sql[i] == ";":
                out.append("".join(buf))
                buf = []
                i += 1
                continue
            buf.append(sql[i])
            i += 1
        else:
            if sql.startswith(tag, i):
                buf.append(tag)
                i += len(tag)
                tag = None
                continue
            buf.append(sql[i])
            i += 1
    if buf:
        out.append("".join(buf))
    return out


def created_tables(files: list[str]) -> set[str]:
    out: set[str] = set()
    for f in files:
        for m in re.finditer(
            r"create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?([a-z_][a-z0-9_]*)",
            (MIGRATIONS / f).read_text(errors="ignore"), re.I,
        ):
            out.add(m.group(1).lower())
    return out


def defined_objects(files: list[str]) -> set[str]:
    """Everything the set defines: tables, views and functions.

    A read of any of these resolves, because the set creates it. This is what
    makes `export_authority_for_user` (a function defined in the same file that
    calls it) a resolved read rather than a false positive.
    """
    out = created_tables(files)
    for f in files:
        txt = (MIGRATIONS / f).read_text(errors="ignore")
        for m in re.finditer(
            r"create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-z_][a-z0-9_]*)",
            txt, re.I,
        ):
            out.add(m.group(1).lower())
        for m in re.finditer(
            r"create\s+(?:or\s+replace\s+)?(?:materialized\s+)?view\s+(?:public\.)?([a-z_][a-z0-9_]*)",
            txt, re.I,
        ):
            out.add(m.group(1).lower())
    return out


def sql_language_reads(files: list[str]) -> list[tuple[str, str, str]]:
    """(file, object_name, table) for tables read by SQL-language bodies."""
    found: list[tuple[str, str, str]] = []
    for f in files:
        sql = strip_comments((MIGRATIONS / f).read_text(errors="ignore"))
        for st in split_statements(sql):
            m = re.search(r"function\s+(?:public\.)?([a-z_][a-z0-9_]*)\s*\(", st, re.I)
            kind = "function"
            if not m:
                m = re.search(
                    r"create\s+(?:or\s+replace\s+)?view\s+(?:public\.)?([a-z_][a-z0-9_]*)",
                    st, re.I)
                kind = "view"
            if not m:
                continue
            # only SQL-language bodies are validated at CREATE time
            if kind == "function" and not re.search(r"\blanguage\s+sql\b", st, re.I):
                continue
            name = m.group(1)
            for p in READ_PATTERNS:
                for mm in re.finditer(p, st, re.I):
                    t = mm.group(1).lower()
                    if t not in SQL_KEYWORDS:
                        found.append((f, f"{kind} {name}()", t))
    return found


def check(files: list[str]) -> list[str]:
    resolved = defined_objects(files)
    problems: list[str] = []
    for f, obj, table in sql_language_reads(files):
        if table in resolved or table in PRESENT_EXTERNALLY:
            continue
        problems.append(
            f"{f}: {obj} reads '{table}', which the set does not create and "
            f"which is not in PRESENT_EXTERNALLY"
        )
    return problems


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument(
        "--plan",
        default=str(APPROVED),
        help="Approved snapshot to check (default: convergence_plan.approved.json). "
             "Deliberately NOT planner output - see the module docstring.",
    )
    args = ap.parse_args()

    source = Path(args.plan)
    if not source.exists():
        print(f"INCONCLUSIVE: no approved snapshot at {source}")
        print("The applied set is the approved snapshot; without it this check "
              "cannot say the set is safe. Run approve_convergence_plan.py first.")
        return 2

    document = json.loads(source.read_text())
    files = document.get("reviewed_apply_set")
    if not isinstance(files, list) or any(not isinstance(x, str) for x in files):
        print(f"INCONCLUSIVE: {source.name} has no valid `reviewed_apply_set`")
        return 2

    problems = check(files)

    print(f"approved set: {len(files)} migrations (from {source.name})")
    print(f"SQL-language reads checked: {len(sql_language_reads(files))}")
    if problems:
        print("\nUNRESOLVED READS (a SQL body is validated at CREATE time):")
        for p in problems:
            print(f"  {p}")
        print("\nFix: add the creating migration to SECURITY_REPAIR_MIGRATIONS in "
              "scripts/validate_convergence_plan.py, or add the table to "
              "PRESENT_EXTERNALLY with justification.")
        return 1
    print("OK: every SQL-language read resolves within the set or is known-present")
    return 0


if __name__ == "__main__":
    sys.exit(main())
