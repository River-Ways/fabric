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

Static analysis only: no database contact, no writes.

FAIL-CLOSED INPUT HANDLING
--------------------------
"Nothing to check" is not "everything passed". A missing, unreadable, malformed,
structurally wrong or EMPTY set is a refusal, never a pass — an empty set means
the plan failed to build, which is not the same as a converged database. This is
the same gate-integrity shape fixed for the sibling checker
`check_reviewed_set_table_coverage.py` (issue #618) and mirrors the distinction
`validate_convergence_plan.py` draws at exit 10.

Exit codes:
  0  the set is non-empty and has no unsafe ordering dependency
  1  the set has an unsafe ALTER-before-CREATE (or forward SQL-body) dependency
  2  the plan is missing, unreadable, malformed, structurally wrong or empty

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
# LANGUAGE sql anywhere in a CREATE FUNCTION statement. Only SQL-language bodies
# are validated at CREATE time; a plpgsql body resolves its relation names at
# first CALL.
RE_LANG_SQL = re.compile(r"\bLANGUAGE\s+sql\b", re.IGNORECASE)
RE_FUNC = re.compile(r"\bCREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\b", re.IGNORECASE)
# Table reads/writes inside a function body. Deliberately conservative: a
# `public.`-qualified name, or an unqualified one after a FROM/JOIN/INTO/UPDATE,
# which is where a relation reference can appear.
RE_TABLE_READ = re.compile(
    r"""(?:\bFROM|\bJOIN|\bINTO|\bUPDATE|\bDELETE\s+FROM)\s+
        (?P<tbl>public\.[A-Za-z_][\w$]*|[A-Za-z_][\w$]*)""",
    re.IGNORECASE | re.VERBOSE,
)
# `EXTRACT(MONTH FROM x)`, `SUBSTRING(a FROM b)`, `TRIM(x FROM y)` and
# `POSITION(a IN b)` all put a non-relation expression after FROM. Detected by
# scanning back for the enclosing keyword, since the match starts at FROM.
RE_NON_TABLE_FROM = re.compile(r"\b(?:EXTRACT|SUBSTRING|TRIM|OVERLAY)\s*\(", re.IGNORECASE)
# `FROM public.staff s` / `JOIN staff AS s` — collect the alias so `FROM s.x`
# (as EXTRACT leaves behind) is not mistaken for a relation.
RE_TABLE_ALIAS = re.compile(
    r"(?:\bFROM|\bJOIN)\s+(?:public\.)?(?P<tbl>[A-Za-z_][\w$]*)"
    r"(?:\s+AS)?\s+(?P<alias>[a-z_][\w$]*)\b",
    re.IGNORECASE,
)
SQL_KEYWORDS = frozenset({
    "where", "on", "group", "order", "limit", "offset", "having", "union",
    "join", "inner", "left", "right", "full", "cross", "lateral", "using",
    "select", "and", "or", "not", "as", "set", "values", "returning",
})


def _aliases(sql: str) -> set[str]:
    """Table aliases in the text, so alias.column is not read as a relation."""
    out: set[str] = set()
    for m in RE_TABLE_ALIAS.finditer(sql):
        a = m.group("alias").lower()
        if a not in SQL_KEYWORDS:
            out.add(a)
    return out


RE_NON_TABLE = re.compile(r"^\s*(?:\(|select\b|values\b)", re.IGNORECASE)
# Names that are never relations: schemas, and the relation-like words that
# appear after FROM/JOIN in ordinary SQL.
NOT_A_TABLE = frozenset({
    "select", "values", "unnest", "generate_series", "lateral", "only",
    "information_schema", "pg_catalog", "pg_temp", "auth", "storage",
    "extensions", "vault", "net", "graphql", "realtime", "supabase_migrations",
})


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


def _all_function_names() -> frozenset[str]:
    """Every function name defined anywhere in the migration tree.

    `FROM get_current_staff()` is a set-returning function, not a table, and
    `FROM information_schema.columns` is a schema. Both would otherwise be
    reported as table references. The function names are read from the tree once
    so the check stays static and deterministic.
    """
    names: set[str] = set()
    for p in MIGRATIONS.glob("*.sql"):
        for m in RE_CREATE_FUNC_NAME.finditer(p.read_text(errors="replace")):
            names.add(m.group("fn").lower())
    return frozenset(names)


RE_CREATE_FUNC_NAME = re.compile(
    r"\bCREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+(?:public\.)?(?P<fn>[A-Za-z_][\w$]*)",
    re.IGNORECASE,
)


def _cte_names(sql: str) -> set[str]:
    """Names introduced by a WITH clause, which are not relations.

    `WITH RECURSIVE walk AS (...)` followed by `FROM walk` refers to the CTE, not
    to a table. Missing this reports a phantom table that no migration creates.
    """
    return {
        m.group(1).lower()
        for m in re.finditer(r"(?:WITH|,)\s*(?:RECURSIVE\s+)?([a-z_][\w$]*)\s+AS\s*\(",
                             sql, re.IGNORECASE)
    }


def function_table_reads(sql: str, known_functions: frozenset[str] = frozenset()) -> set[str]:
    """Return tables a SQL-language function body reads or writes.

    A SQL-language body is parsed and its relations resolved at CREATE time, so a
    body naming a table that does not yet exist aborts the migration with 42704
    (`relation ... does not exist`). That is how the convergence set failed:
    `zzzc_my_security_events.sql` is LANGUAGE sql and reads
    `public.security_audit_log`, whose creator was in no apply set.

    plpgsql bodies are deliberately NOT included. Postgres resolves relation
    names inside a plpgsql body at first CALL, not at CREATE, so such a
    dependency cannot abort an apply — it is a runtime failure. It is a real
    defect class (production carries `log_security_event` without its table), but
    it is not an ordering hazard, and reporting it here would conflate the two.
    """
    tables: set[str] = set()
    for stmt in split_statements(sql):
        if not RE_FUNC.search(stmt) or not RE_LANG_SQL.search(stmt):
            continue
        # Only the body matters; the signature can name parameter types freely.
        body = stmt
        aliases = _aliases(body) | _cte_names(body)
        for m in RE_TABLE_READ.finditer(body):
            raw = m.group("tbl")
            if RE_NON_TABLE.match(raw):
                continue
            # `EXTRACT(MONTH FROM s.date_of_birth)` — the FROM belongs to the
            # function call, and `s` is a table alias. Neither is a relation.
            if RE_NON_TABLE_FROM.search(body[max(0, m.start() - 24):m.start()]):
                continue
            # A schema-qualified reference outside `public` is not a public table.
            if "." in raw and not raw.lower().startswith("public."):
                continue
            name = norm(raw)
            if name in NOT_A_TABLE or name in known_functions or name in aliases:
                continue
            # A bare name followed by `(` is a function call, not a relation.
            tail = body[m.end():m.end() + 1]
            if tail == "(" and not raw.lower().startswith("public."):
                continue
            tables.add(name)
    return tables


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


def load_plan(path: Path) -> tuple[list[str], str | None]:
    """Read and validate the plan. Returns (files, error).

    `error` is a human-readable refusal or None. Every structural problem is a
    refusal, never a pass: a missing, unreadable, malformed, non-object or EMPTY
    set means the plan failed to build, which is not the same as a converged
    database. This mirrors `check_reviewed_set_table_coverage.py` (issue #618).
    """
    if not path.exists():
        return [], f"plan not found: {path}"
    try:
        raw = path.read_text()
    except OSError as exc:
        return [], f"plan could not be read: {path} ({exc})"
    try:
        data = json.loads(raw)
    except json.JSONDecodeError as exc:
        return [], f"plan is not valid JSON: {path} ({exc})"

    if isinstance(data, dict):
        for key in ("reviewed_apply_set", "apply_set", "migrations"):
            if key in data:
                entries = data[key]
                if not isinstance(entries, list):
                    return [], (
                        f"{key!r} must be a list, got {type(entries).__name__}: {path}"
                    )
                if not entries:
                    return [], (
                        f"reviewed set is EMPTY: {path}\n"
                        f"  An empty set is refused rather than reported as OK — it "
                        f"cannot be distinguished from a plan that failed to build. "
                        f"If the database is genuinely converged, prove it with "
                        f"`validate_convergence_plan.py --verify-live`."
                    )
                bad = [f for f in entries if not isinstance(f, str)]
                if bad:
                    return [], (
                        f"{key!r} entries must be migration filenames, got "
                        f"{[type(f).__name__ for f in bad][:5]}: {path}"
                    )
                return list(entries), None
        return [], f"plan has no reviewed set key: {path}"
    if isinstance(data, list):
        if not data:
            return [], (
                f"reviewed set is EMPTY: {path}\n"
                f"  An empty set is refused rather than reported as OK — it cannot "
                f"be distinguished from a plan that failed to build. If the database "
                f"is genuinely converged, prove it with "
                f"`validate_convergence_plan.py --verify-live`."
            )
        bad = [f for f in data if not isinstance(f, str)]
        if bad:
            return [], (
                f"plan entries must be migration filenames, got "
                f"{[type(f).__name__ for f in bad][:5]}: {path}"
            )
        return list(data), None
    return [], f"plan must be a JSON object or list, got {type(data).__name__}: {path}"


def check(files: list[str], label: str, target_tables: set[str] | None = None) -> int:
    known_functions = _all_function_names()
    creates: dict[tuple[str, str], int] = {}
    creates_table: dict[str, int] = {}
    reads_by_index: list[set[tuple[str, str]]] = []
    body_reads_by_index: list[set[str]] = []
    guarded_total = 0
    for idx, name in enumerate(files):
        p = MIGRATIONS / name
        if not p.exists():
            print(f"FAIL  {label}: migration file absent: {name}", file=sys.stderr)
            return 1
        text = p.read_text(errors="replace")
        adds, alters, guarded = reads(text)
        for pair in adds:
            creates.setdefault(pair, idx)
        # Table-level creation index, for the SQL-body reference check below.
        for m in RE_CREATE_TABLE.finditer(text):
            creates_table.setdefault(norm(m.group("tbl")), idx)
        reads_by_index.append(alters)
        body_reads_by_index.append(function_table_reads(text, known_functions))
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

    # SQL-language function bodies referencing a table the set creates later.
    # A SQL body is validated at CREATE, so this aborts the apply — the same
    # class of hazard as ALTER-before-CREATE, and it was the shape that hid the
    # missing security_audit_log: the referenced table was created by no file in
    # the set at all, so nothing here pointed at it.
    for idx, refs in enumerate(body_reads_by_index):
        for tbl in sorted(refs):
            creator = creates_table.get(tbl)
            if creator is not None and creator > idx:
                unsafe.append(
                    f"{files[idx]} reads table {tbl} in a SQL-language body, but "
                    f"{files[creator]} (index {creator} > {idx}) is what creates it"
                )
            elif creator is None:
                info.append(
                    f"{files[idx]} reads table {tbl} in a SQL-language body "
                    f"(created outside the set — must pre-exist)"
                )

    if unsafe:
        print(f"FAIL  {label}: {len(unsafe)} ordering dependency/dependencies unsafe", file=sys.stderr)
        for u in unsafe:
            print(f"        {u}", file=sys.stderr)
        return 1

    # Live target check. Everything above is static: "created outside the set —
    # must pre-exist" is an ASSUMPTION, and the script holds no database
    # connection to test it. That assumption is exactly what hid this defect —
    # `security_audit_log` was assumed present in production and was not. When a
    # target is supplied, verify instead of assuming.
    if target_tables is not None:
        # Only tables the set does NOT create need to pre-exist. A table the set
        # creates before its reader is already handled above, and re-flagging it
        # here would make the check unusable on the very fix it demands.
        must_preexist = sorted({
            t
            for refs in body_reads_by_index
            for t in refs
            if t not in creates_table
        })
        absent = [t for t in must_preexist if t not in target_tables]
        if absent:
            print(
                f"FAIL  {label}: {len(absent)} table(s) read by a SQL-language body "
                f"are absent from the target database:",
                file=sys.stderr,
            )
            for t in absent:
                print(f"        {t}", file=sys.stderr)
            print(
                "      These must be created by the set (ordered before their reader) "
                "or already exist in the target.",
                file=sys.stderr,
            )
            return 1
    print(
        f"ok    {label}: {len(files)} migrations, no unguarded ALTER-before-CREATE dependency"
        f" ({guarded_total} existence-guarded ALTER(s) excluded)"
    )
    cols = [i for i in info if " alters " in i]
    bodies = [i for i in info if "SQL-language body" in i]
    if cols:
        print(f"      {len(cols)} column(s) altered that the set does not create (must pre-exist in the target):")
        for i in cols[:10]:
            print(f"        {i}")
        if len(cols) > 10:
            print(f"        … and {len(cols) - 10} more")
    if bodies:
        print(f"      {len(bodies)} table reference(s) in SQL-language bodies resolved outside the set"
              f"{' (verified against the target)' if target_tables is not None else ' (UNVERIFIED — pass --target-db to check)'}:")
        for i in bodies[:10]:
            print(f"        {i}")
        if len(bodies) > 10:
            print(f"        … and {len(bodies) - 10} more")
    return 0


def target_table_names(dsn: str) -> set[str]:
    """Read public table names from the target. Read-only, one catalog query."""
    import subprocess
    q = ("select table_name from information_schema.tables "
         "where table_schema='public'")
    r = subprocess.run(["psql", dsn, "-tAc", q], capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"--target-db query failed: {r.stderr.strip()}")
    return {ln.strip() for ln in r.stdout.splitlines() if ln.strip()}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--plan", type=Path, default=APPROVED)
    ap.add_argument("--all", action="store_true", help="check the entire migration chain")
    ap.add_argument("--target-db", metavar="DSN", default=None,
                    help="verify 'must pre-exist' against this database instead of assuming it")
    args = ap.parse_args()

    target = target_table_names(args.target_db) if args.target_db else None

    if args.all:
        files = sorted(p.name for p in MIGRATIONS.glob("*.sql"))
        return check(files, "full chain", target)

    files, err = load_plan(args.plan)
    if err:
        print(f"REFUSED: {err}", file=sys.stderr)
        return 2
    return check(files, f"apply set ({args.plan.name})", target)


if __name__ == "__main__":
    sys.exit(main())
