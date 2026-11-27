#!/usr/bin/env python3
"""Replay-safety guard for tenant-scoped RLS policies (issue #645).

The migration chain is applied from empty and, in a convergence replay, applied a
second time over an existing schema with ON_ERROR_STOP=1. A file that aborts part
way through leaves whatever it had already executed in place. Issue #645 is that
class of defect: on replay `074_critical_rls_fix.sql` aborted before its `user_xp`
lockdown, and `041_business_insert_policy.sql` re-created a world-open
`FOR ALL USING (true)` policy on `user_xp`, so the replay ended with the table
readable by `anon`.

This checker replays the chain twice through a statement-level model, aborting a
file at the first statement that would fail on an existing object (as
ON_ERROR_STOP does), then asserts the resulting state is safe:

  * RLS stays enabled on every guarded table
  * no world-open policy (USING/CHECK `true` with no tenant predicate) exists
  * `anon`/`PUBLIC` holds no privilege on the guarded table
  * the tenant-scoped own-row policies exist

It is static: no PostgreSQL server is required and none is claimed. A real
`postgres` replay remains the authoritative proof and is NOT performed here.

Usage:
  python3 scripts/check_migration_policy_replay_guards.py [--root DIR]
                                                          [--table user_xp]
Exit codes: 0 = safe, 1 = unsafe state, 2 = usage/IO error.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

DEFAULT_TABLE = "user_xp"
TENANT_POLICY_PREFIX = "user_xp_own_"

POLICY_NAME = r'(?:"([^"]+)"|([A-Za-z_][A-Za-z0-9_]*))'
TABLE_NAME = r'(?:(?:public)\.)?(?:"([^"]+)"|([A-Za-z_][A-Za-z0-9_]*))'


def _pick(*groups: str | None) -> str:
    for g in groups:
        if g:
            return g.lower()
    return ""


def split_statements(sql: str) -> list[str]:
    """Split SQL on top-level semicolons, ignoring strings, comments and $$ bodies."""
    out: list[str] = []
    buf: list[str] = []
    i, n = 0, len(sql)
    tag: str | None = None
    while i < n:
        if tag is not None:
            if sql.startswith(tag, i):
                buf.append(tag)
                i += len(tag)
                tag = None
            else:
                buf.append(sql[i])
                i += 1
            continue
        if sql.startswith("--", i):
            j = sql.find("\n", i)
            j = n if j < 0 else j
            buf.append(sql[i:j])
            i = j
            continue
        if sql.startswith("/*", i):
            j = sql.find("*/", i + 2)
            j = n if j < 0 else j + 2
            buf.append(sql[i:j])
            i = j
            continue
        ch = sql[i]
        if ch == "'":
            j = i + 1
            while j < n:
                if sql[j] == "'" and sql[j - 1] != "\\":
                    break
                j += 1
            buf.append(sql[i:j + 1])
            i = j + 1
            continue
        if ch == "$":
            m = re.match(r"\$[A-Za-z_]*\$", sql[i:])
            if m:
                tag = m.group(0)
                buf.append(tag)
                i += len(tag)
                continue
        if ch == ";":
            stmt = "".join(buf).strip()
            if stmt:
                out.append(stmt)
            buf = []
            i += 1
            continue
        buf.append(ch)
        i += 1
    tail = "".join(buf).strip()
    if tail:
        out.append(tail)
    return out


def strip_comments(stmt: str) -> str:
    stmt = re.sub(r"/\*.*?\*/", " ", stmt, flags=re.S)
    return re.sub(r"--[^\n]*", " ", stmt)


def is_world_open(policy_body: str) -> bool:
    body = policy_body.lower()
    if "auth.uid()" in body or "auth.uid ()" in body:
        return False
    return bool(re.search(r"\busing\s*\(\s*true\s*\)", body) or
                re.search(r"\bwith\s+check\s*\(\s*true\s*\)", body))


class State:
    def __init__(self) -> None:
        self.policies: dict[tuple[str, str], str] = {}
        self.indexes: set[str] = set()
        self.tables: set[str] = set()
        self.triggers: set[tuple[str, str]] = set()
        self.functions: set[str] = set()
        self.rls: dict[str, bool] = {}
        self.grants: dict[tuple[str, str], set[str]] = {}

    def grant(self, table: str, role: str, privs: set[str]) -> None:
        self.grants.setdefault((table, role), set()).update(privs)

    def revoke(self, table: str, role: str, privs: set[str] | None) -> None:
        key = (table, role)
        if privs is None:
            self.grants[key] = set()
        else:
            self.grants.setdefault(key, set()).difference_update(privs)


def apply_statement(stmt: str, state: State, replay: bool) -> str | None:
    """Apply one statement. Returns an error string when it would abort the file."""
    s = strip_comments(stmt).strip()
    low = s.lower()
    if not low:
        return None

    m = re.match(rf"drop\s+policy\s+(?:if\s+exists\s+)?{POLICY_NAME}\s+on\s+{TABLE_NAME}", s, re.I)
    if m:
        state.policies.pop((_pick(m.group(3), m.group(4)), _pick(m.group(1), m.group(2))), None)
        return None

    m = re.match(rf"create\s+policy\s+{POLICY_NAME}\s+on\s+{TABLE_NAME}(.*)$", s, re.I | re.S)
    if m:
        table = _pick(m.group(3), m.group(4))
        name = _pick(m.group(1), m.group(2))
        if (table, name) in state.policies:
            return f'policy "{name}" for table "{table}" already exists'
        state.policies[(table, name)] = m.group(5)
        return None

    m = re.match(rf"alter\s+table\s+(?:if\s+exists\s+)?{TABLE_NAME}\s+(enable|disable)\s+row\s+level\s+security", s, re.I)
    if m:
        state.rls[_pick(m.group(1), m.group(2))] = m.group(3).lower() == "enable"
        return None

    m = re.match(rf"(grant|revoke)\s+(all|select|insert|update|delete|execute|[a-z_,\s]+?)\s+on\s+(?:table\s+)?{TABLE_NAME}\s+(?:to|from)\s+(.+)$", s, re.I)
    if m:
        verb, privs_raw, table, roles_raw = m.group(1).lower(), m.group(2).lower(), _pick(m.group(3), m.group(4)), m.group(5)
        privs = None if privs_raw == "all" else {p.strip() for p in privs_raw.split(",") if p.strip()}
        for role in (r.strip().strip('"').lower() for r in roles_raw.split(",")):
            if verb == "grant":
                state.grant(table, role, privs or {"all"})
            else:
                state.revoke(table, role, privs)
        return None

    m = re.match(rf"create\s+(unique\s+)?index\s+(?:concurrently\s+)?(if\s+not\s+exists\s+)?{POLICY_NAME}\s+on\s+{TABLE_NAME}", s, re.I)
    if m:
        name = _pick(m.group(3), m.group(4))
        if m.group(2):
            state.indexes.add(name)
            return None
        if name in state.indexes:
            return f'relation "{name}" already exists'
        state.indexes.add(name)
        return None

    m = re.match(rf"drop\s+index\s+(?:if\s+exists\s+)?{POLICY_NAME}", s, re.I)
    if m:
        state.indexes.discard(_pick(m.group(1), m.group(2)))
        return None

    m = re.match(rf"create\s+table\s+(if\s+not\s+exists\s+)?{TABLE_NAME}", s, re.I)
    if m:
        table = _pick(m.group(2), m.group(3))
        if not m.group(1) and table in state.tables:
            return f'relation "{table}" already exists'
        state.tables.add(table)
        return None

    m = re.match(rf"create\s+(or\s+replace\s+)?function\s+([a-z0-9_.\"]+)\s*\(", s, re.I)
    if m:
        fn = m.group(2).lower()
        if not m.group(1) and fn in state.functions:
            return f'function "{fn}" already exists'
        state.functions.add(fn)
        return None

    m = re.match(rf"create\s+trigger\s+{POLICY_NAME}", s, re.I)
    if m:
        name = _pick(m.group(1), m.group(2))
        table_m = re.search(rf"\bon\s+{TABLE_NAME}", s, re.I)
        table = _pick(table_m.group(1), table_m.group(2)) if table_m else ""
        if (table, name) in state.triggers:
            return f'trigger "{name}" for relation "{table}" already exists'
        state.triggers.add((table, name))
        return None

    m = re.match(rf"drop\s+trigger\s+(?:if\s+exists\s+)?{POLICY_NAME}\s+on\s+{TABLE_NAME}", s, re.I)
    if m:
        state.triggers.discard((_pick(m.group(3), m.group(4)), _pick(m.group(1), m.group(2))))
        return None

    return None


def replay_chain(root: Path, table: str) -> tuple[State, list[str], list[str]]:
    migrations = sorted((root / "supabase" / "migrations").glob("*.sql"))
    if not migrations:
        raise FileNotFoundError(f"no migrations under {root / 'supabase' / 'migrations'}")
    state = State()
    aborts: list[str] = []
    for path in migrations:
        statements = split_statements(path.read_text(encoding="utf-8", errors="replace"))
        for stmt in statements:
            err = apply_statement(stmt, state, replay=False)
            if err:
                aborts.append(f"pass1 {path.name}: {err}")
                break
    return state, [m.name for m in migrations], aborts


def replay_again(root: Path, state: State) -> list[str]:
    """Second application over the existing schema; a file stops at its first error."""
    migrations = sorted((root / "supabase" / "migrations").glob("*.sql"))
    aborts: list[str] = []
    for path in migrations:
        for stmt in split_statements(path.read_text(encoding="utf-8", errors="replace")):
            err = apply_statement(stmt, state, replay=True)
            if err:
                aborts.append(f"replay {path.name}: {err}")
                break
    return aborts


def check(root: Path, table: str) -> list[str]:
    state, _, pass1_aborts = replay_chain(root, table)
    replay_aborts = replay_again(root, state)
    problems: list[str] = []

    if not state.rls.get(table):
        problems.append(f"RLS is not enabled on public.{table} after replay")

    for (tbl, name), body in sorted(state.policies.items()):
        if tbl == table and is_world_open(body):
            problems.append(f'world-open policy "{name}" on public.{table} survives replay')

    for role in ("anon", "public"):
        privs = state.grants.get((table, role), set())
        if privs:
            problems.append(f"role {role} still holds {sorted(privs)} on public.{table}")

    own = [n for (tbl, n) in state.policies if tbl == table and n.startswith(TENANT_POLICY_PREFIX)]
    if not own:
        problems.append(f"no tenant-scoped {TENANT_POLICY_PREFIX}* policies on public.{table}")

    if problems:
        print("-- replay aborts observed (expected for unrelated legacy files) --")
        for line in pass1_aborts + replay_aborts:
            print(f"   {line}")
    return problems


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", default=".", help="repository root (default: .)")
    ap.add_argument("--table", default=DEFAULT_TABLE, help=f"guarded table (default: {DEFAULT_TABLE})")
    args = ap.parse_args(argv)

    root = Path(args.root).resolve()
    try:
        problems = check(root, args.table)
    except FileNotFoundError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    if problems:
        for p in problems:
            print(f"FAIL  {p}")
        return 1
    print(f"ok    public.{args.table} stays tenant-scoped across a migration replay")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
