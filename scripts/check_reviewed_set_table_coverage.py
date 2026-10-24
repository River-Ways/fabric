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

WHICH SET IS INSPECTED
----------------------
The approved plan is the set production is AUTHORISED to apply, so that is what
this check reads by default. An earlier version defaulted to the unapproved
`convergence_plan.json`; because `scripts/governance/checks.py` invokes the
script with no `--plan`, the gate inspected whichever file happened to sit at
the unapproved path. If the two ever diverged, the gate could validate one set
while production applied another and still report PASS. The sibling
`check_convergence_order_dependencies.py` already defaults to the approved plan;
this now matches that convention.

FAIL-CLOSED INPUT HANDLING
--------------------------
"Nothing to check" is not "everything passed". A missing, unreadable, malformed,
structurally wrong or EMPTY set is a refusal, never a pass — an empty set means
the plan failed to build, which is not the same as a converged database. The
same distinction is modelled by `validate_convergence_plan.py` exit 10.

AUTHORISATION BINDING
---------------------
Every migration in the set must carry a valid sha256 pin matching the file on
disk. The set is only authorised if each member is bound to the content that was
reviewed, so an absent pin is a refusal rather than a skip — otherwise adding a
migration without pinning it would slip past the check. Entries must be bare
migration filenames; a path (absolute, relative or containing a separator) is
refused so the check cannot be pointed outside supabase/migrations. Both rules
mirror validate_convergence_plan.py (exit 8 and exit 9 respectively).

Exit codes:
  0  every SQL-language read resolves (non-empty, fully pinned set)
  1  at least one read does not resolve
  2  the plan is missing, unreadable, malformed, structurally wrong or empty
  3  the set is not bound to reviewed content: a migration is absent, unpinned,
     has a malformed pin, resolves outside the tree, or its sha256 differs
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"
APPROVED = ROOT / "supabase" / "contract" / "convergence_plan.approved.json"

# A set entry is a bare migration FILENAME, never a path. Mirrors the guard in
# validate_convergence_plan.py (exit 9 there) so both scripts agree on shape. The
# character class excludes '/' and '\\', which is what makes traversal and
# directory escapes impossible; the resolve() check in verify_against_disk is
# defence in depth behind it.
NAME_RE = re.compile(r"^[A-Za-z0-9_.-]+\.sql$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")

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


def load_plan(path: Path) -> tuple[list[str], dict[str, str], str | None]:
    """Read and validate the plan. Returns (files, sha256_pins, error).

    `error` is a human-readable refusal or None. Every structural problem is a
    refusal, never a pass: an empty or unreadable set means the plan failed to
    build, which is not the same as a converged database.
    """
    if not path.exists():
        return [], {}, (
            f"plan not found: {path}\n"
            f"  The approved set is the one production is authorised to apply. "
            f"If convergence is already complete, verify with "
            f"`validate_convergence_plan.py --verify-live`."
        )
    try:
        raw = path.read_text()
    except OSError as exc:
        return [], {}, f"plan could not be read: {path} ({exc})"

    try:
        data = json.loads(raw)
    except json.JSONDecodeError as exc:
        return [], {}, f"plan is not valid JSON: {path} ({exc})"

    if not isinstance(data, dict):
        return [], {}, (
            f"plan must be a JSON object, got {type(data).__name__}: {path}"
        )

    files = data.get("reviewed_apply_set")
    if files is None:
        return [], {}, (
            f"plan has no 'reviewed_apply_set' key: {path}\n"
            f"  Present keys: {sorted(data.keys())}"
        )
    if not isinstance(files, list):
        return [], {}, (
            f"'reviewed_apply_set' must be a list, got {type(files).__name__}: {path}"
        )
    if not files:
        return [], {}, (
            f"reviewed set is EMPTY: {path}\n"
            f"  An empty set is refused rather than reported as OK — it cannot be "
            f"distinguished from a plan that failed to build. If the database is "
            f"genuinely converged, prove it with "
            f"`validate_convergence_plan.py --verify-live`."
        )
    bad = [f for f in files if not isinstance(f, str) or not NAME_RE.match(f)]
    if bad:
        return [], {}, (
            f"'reviewed_apply_set' entries must be bare migration filenames "
            f"matching {NAME_RE.pattern}; unexpected entries: {bad[:5]}\n"
            f"  A path (absolute, relative or containing a separator) is refused "
            f"here so the check cannot be pointed outside supabase/migrations."
        )

    pins = data.get("migration_sha256")
    if pins is None:
        return [], {}, (
            f"plan has no 'migration_sha256' pins: {path}\n"
            f"  Without pins the set is not bound to reviewed content, so "
            f"checking its SQL bodies would not prove anything about what "
            f"production applies."
        )
    if not isinstance(pins, dict):
        return [], {}, (
            f"'migration_sha256' must be an object, "
            f"got {type(pins).__name__}: {path}"
        )
    return files, pins, None


def verify_against_disk(files: list[str], pins: dict[str, str]) -> list[str]:
    """Refuse a set whose migrations are absent, unpinned or pinned to other content.

    Every migration in the set must carry a valid sha256 pin. An absent or
    malformed pin is a refusal, not a skip: the set is only authorised if each
    member is bound to the content that was reviewed. This mirrors
    validate_convergence_plan.py exit 8 ("approved snapshot has no sha256 for
    {m}"), so the two scripts agree on what "pinned" means.
    """
    problems: list[str] = []
    root = MIGRATIONS.resolve()
    for f in files:
        # Shape is re-asserted here because this function is the one that reads
        # from disk; a caller passing an unchecked list cannot escape the tree.
        if not NAME_RE.match(f):
            problems.append(f"{f!r}: not a bare migration filename")
            continue

        p = (MIGRATIONS / f)
        if not p.exists():
            problems.append(f"{f}: named in the set but missing from {MIGRATIONS}")
            continue
        if not p.resolve().is_relative_to(root):
            problems.append(f"{f}: resolves outside {MIGRATIONS}")
            continue

        pin = pins.get(f)
        if pin is None:
            problems.append(
                f"{f}: no sha256 pin — every migration in the set must be bound "
                f"to the content that was reviewed"
            )
            continue
        if not isinstance(pin, str) or not SHA256_RE.match(pin):
            problems.append(
                f"{f}: malformed sha256 pin {pin!r} (expected 64 lowercase hex)"
            )
            continue

        actual = hashlib.sha256(p.read_bytes()).hexdigest()
        if actual != pin:
            problems.append(
                f"{f}: sha256 differs from the approved pin "
                f"(approved {pin[:12]}…, on disk {actual[:12]}…)"
            )
    return problems


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument(
        "--plan",
        default=str(APPROVED),
        help="plan JSON to inspect (default: the APPROVED plan)",
    )
    args = ap.parse_args()

    files, pins, err = load_plan(Path(args.plan))
    if err:
        print(f"REFUSED: {err}")
        return 2

    drift = verify_against_disk(files, pins)
    if drift:
        print("REFUSED: the set does not match the approved snapshot on disk:")
        for d in drift:
            print(f"  {d}")
        print("\nRe-review and regenerate convergence_plan.approved.json.")
        return 3

    problems = check(files)
    print(f"reviewed set: {len(files)} migrations")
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
