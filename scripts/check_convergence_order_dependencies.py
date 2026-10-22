#!/usr/bin/env python3
"""Refuse a convergence apply set whose ordering is unsafe.

Applying a set of migrations in order is not the same as applying them to a
database that already contains every earlier migration. A closure migration may
ALTER a column that an *earlier-in-the-set* file creates, but if the creator
comes *later* in the set the ALTER runs first and raises 42703, aborting the
apply partway through.

That is not hypothetical. In this repository
`zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql` ends with

    ALTER TABLE public.business_entitlements ALTER COLUMN feature DROP NOT NULL;

and production has no `feature` column on that table at all. The column is
created only by `20261008200500_shadowed_column_repair.sql`. The closure is safe
if and only if that file precedes it. Nothing in the plan format expressed that
dependency, so ordering was load-bearing but unchecked.

This checker makes it explicit and fail-closed:

  * For every `ALTER TABLE t ALTER COLUMN c` (also DROP/ADD CONSTRAINT on a
    column) in file at index i, find the earliest file that ADDs column c to t.
  * If that creator is at index j > i, the set is UNSAFE -> exit 1.
  * If no file in the set creates the column, the column must already exist in
    the target database; that is reported as INFO (not a failure), because it is
    the normal case for a production-already-has-it column.

Static analysis only: no database contact, no writes. Exits 0 when safe.

Usage:
  python3 scripts/check_convergence_order_dependencies.py            # approved plan
  python3 scripts/check_convergence_order_dependencies.py --all      # whole chain
  python3 scripts/check_convergence_order_dependencies.py --plan FILE
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
APPROVED = ROOT / "supabase" / "contract" / "convergence_plan.approved.json"

# ALTER TABLE [IF EXISTS] [ONLY] [schema.]t ALTER [COLUMN] c ...
RE_ALTER_COL = re.compile(
    r"""ALTER\s+TABLE\s+(?:IF\s+EXISTS\s+)?(?:ONLY\s+)?(?P<tbl>[A-Za-z_][\w$]*(?:\.[A-Za-z_][\w$]*)?)
        \s+ALTER\s+(?:COLUMN\s+)?(?P<col>[A-Za-z_][\w$]*)
        \s+(?P<rest>DROP\s+NOT\s+NULL|SET\s+NOT\s+NULL|TYPE\s|SET\s+DEFAULT|DROP\s+DEFAULT)""",
    re.IGNORECASE | re.VERBOSE,
)
# CREATE TABLE [IF NOT EXISTS] [schema.]t (
RE_CREATE_TABLE = re.compile(
    r"CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?(?P<tbl>[A-Za-z_][\w$]*(?:\.[A-Za-z_][\w$]*)?)\s*\(",
    re.IGNORECASE,
)
# A statement may name a table once and then ADD COLUMN several times:
#   ALTER TABLE t ADD COLUMN a int, ADD COLUMN b text;
# Only the first ADD carries the ALTER TABLE prefix, so each ADD must be
# attributed to the most recent table named earlier in the same statement.
RE_TABLE_REF = re.compile(
    r"""(?:ALTER|CREATE)\s+TABLE\s+(?:IF\s+EXISTS\s+|IF\s+NOT\s+EXISTS\s+)?(?:ONLY\s+)?
        (?P<tbl>[A-Za-z_][\w$]*(?:\.[A-Za-z_][\w$]*)?)""",
    re.IGNORECASE | re.VERBOSE,
)
RE_ADD_COL = re.compile(
    r"ADD\s+COLUMN\s+(?:IF\s+NOT\s+EXISTS\s+)?(?P<col>[A-Za-z_][\w$]*)",
    re.IGNORECASE,
)


def norm(name: str) -> str:
    """Strip a public. qualifier so `public.payments` and `payments` agree."""
    n = name.lower()
    return n.split(".", 1)[1] if n.startswith("public.") else n


def split_statements(sql: str) -> list[str]:
    """Split on semicolons that are not inside a dollar-quoted body.

    A dollar-quoted body may contain semicolons; treating them as separators
    would make the ALTER/ADD attribution below read code that is never executed
    at the top level. Comment lines are dropped first.
    """
    sql = re.sub(r"--[^\n]*", "", sql)
    out: list[str] = []
    buf: list[str] = []
    tag: str | None = None
    i = 0
    while i < len(sql):
        m = re.match(r"\$[A-Za-z_]*\$", sql[i:]) if sql[i] == "$" else None
        if m:
            if tag is None:
                tag = m.group(0)
            elif tag == m.group(0):
                tag = None
            buf.append(m.group(0))
            i += len(m.group(0))
            continue
        ch = sql[i]
        if ch == ";" and tag is None:
            out.append("".join(buf))
            buf = []
        else:
            buf.append(ch)
        i += 1
    if buf:
        out.append("".join(buf))
    return [s for s in out if s.strip()]


def reads(sql: str) -> tuple[set[tuple[str, str]], set[tuple[str, str]], set[tuple[str, str]]]:
    """Return (adds, alters, guarded_alters) as {(table, column)} pairs.

    A guarded ALTER is one whose statement first tests that the column exists in
    `information_schema.columns`, e.g.

        IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                        WHERE table_name='t' AND column_name='c') THEN ...
        ALTER TABLE t ALTER COLUMN c DROP NOT NULL;

    Those cannot raise 42703 on a database that lacks the column, so they are
    reported separately instead of failing the check.
    """
    adds: set[tuple[str, str]] = set()
    alters: set[tuple[str, str]] = set()
    guarded: set[tuple[str, str]] = set()
    for stmt in split_statements(sql):
        # Attribute every ADD COLUMN to the nearest preceding table reference in
        # this statement, so `ALTER TABLE t ADD COLUMN a, ADD COLUMN b` records
        # both a and b against t.
        table_refs = [(m.start(), norm(m.group("tbl"))) for m in RE_TABLE_REF.finditer(stmt)]
        for m in RE_ADD_COL.finditer(stmt):
            prior = [t for pos, t in table_refs if pos < m.start()]
            if prior:
                adds.add((prior[-1], m.group("col").lower()))
        for m in RE_CREATE_TABLE.finditer(stmt):
            tbl = norm(m.group("tbl"))
            body = stmt[m.end():]
            # Column definitions are the comma-separated head of the body, before
            # the first table constraint keyword.
            head = re.split(
                r"\b(?:PRIMARY\s+KEY|UNIQUE|FOREIGN\s+KEY|CHECK|CONSTRAINT|EXCLUDE)\b",
                body, maxsplit=1, flags=re.IGNORECASE,
            )[0]
            for part in head.split(","):
                col = re.match(r"\s*([A-Za-z_][\w$]*)\s+", part)
                if col:
                    adds.add((tbl, col.group(1).lower()))
        exists_guarded = "information_schema.columns" in stmt.lower()
        for m in RE_ALTER_COL.finditer(stmt):
            pair = (norm(m.group("tbl")), m.group("col").lower())
            (guarded if exists_guarded else alters).add(pair)
    return adds, alters, guarded


def load_plan(path: Path) -> list[str]:
    data = json.loads(path.read_text())
    if isinstance(data, dict):
        for key in ("reviewed_apply_set", "apply_set", "migrations"):
            if key in data:
                return list(data[key])
        raise SystemExit(f"{path}: no reviewed set found")
    if isinstance(data, list):
        return list(data)
    raise SystemExit(f"{path}: unrecognised plan shape")


def check(files: list[str], label: str) -> int:
    creates: dict[tuple[str, str], int] = {}
    reads_by_index: list[set[tuple[str, str]]] = []
    guarded_total = 0
    for idx, name in enumerate(files):
        p = MIGRATIONS / name
        if not p.exists():
            print(f"FAIL  {label}: migration file absent: {name}", file=sys.stderr)
            return 1
        adds, alters, guarded = reads(p.read_text(errors="replace"))
        for pair in adds:
            creates.setdefault(pair, idx)
        reads_by_index.append(alters)
        guarded_total += len(guarded)

    unsafe: list[str] = []
    info: list[str] = []
    for idx, alters in enumerate(reads_by_index):
        for pair in sorted(alters):
            creator = creates.get(pair)
            if creator is None:
                info.append(f"{files[idx]} alters {pair[0]}.{pair[1]} (created outside the set — must pre-exist)")
            elif creator > idx:
                unsafe.append(
                    f"{files[idx]} alters {pair[0]}.{pair[1]}, but {files[creator]} "
                    f"(index {creator} > {idx}) is what creates it"
                )

    if unsafe:
        print(f"FAIL  {label}: {len(unsafe)} ordering dependency/dependencies unsafe", file=sys.stderr)
        for u in unsafe:
            print(f"        {u}", file=sys.stderr)
        return 1
    print(
        f"ok    {label}: {len(files)} migrations, no unguarded ALTER-before-CREATE dependency"
        f" ({guarded_total} existence-guarded ALTER(s) excluded)"
    )
    if info:
        print(f"      {len(info)} column(s) altered that the set does not create (must pre-exist in the target):")
        for i in info[:10]:
            print(f"        {i}")
        if len(info) > 10:
            print(f"        … and {len(info) - 10} more")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--plan", type=Path, default=APPROVED)
    ap.add_argument("--all", action="store_true", help="check the entire migration chain")
    args = ap.parse_args()

    if args.all:
        files = sorted(p.name for p in MIGRATIONS.glob("*.sql"))
        return check(files, "full chain")

    if not args.plan.exists():
        print(f"FAIL  plan not found: {args.plan}", file=sys.stderr)
        return 1
    return check(load_plan(args.plan), f"apply set ({args.plan.name})")


if __name__ == "__main__":
    sys.exit(main())
