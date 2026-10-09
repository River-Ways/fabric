#!/usr/bin/env python3
"""
Detect tables whose later definitions can never take effect.

Every definition in the chain uses `CREATE TABLE IF NOT EXISTS`. Postgres keeps
the first one and silently ignores the rest, so any column that appears ONLY in
a later definition is never created — and nothing reports it. The migration
applies "successfully"; the failure surfaces much later as a runtime 42703 in a
page that writes that column.

This is not hypothetical. It shipped: `notification_preferences` is defined in
013, 036 and 040, so 036's 24 `in_app_*`/`email_*`/`sms_*` columns were never
created, and "Save preferences" failed on every attempt in production.

What this script does
---------------------
1. Parse every migration in filename order.
2. Record, per table, the columns in each `CREATE TABLE [IF NOT EXISTS]` body
   and the file that declares it.
3. For any table declared more than once, report columns that appear only in a
   later declaration — those are the ones that silently never land.
4. Compare against a committed baseline so the check is a ratchet: existing
   debt is recorded and may only shrink, while a NEW shadowed definition fails.

`ALTER TABLE ... ADD COLUMN IF NOT EXISTS` is the supported repair path and is
counted as a real declaration, so a table already repaired stops being reported.

Exit codes: 0 = no new shadowed columns, 1 = new ones found (or baseline stale).
"""

from __future__ import annotations

import json
import os
import re
import sys
from collections import defaultdict

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MIGRATIONS = os.path.join(REPO, 'supabase', 'migrations')
BASELINE = os.path.join(REPO, 'scripts', 'shadowed_table_baseline.json')

# Column definitions we deliberately ignore: they are either not real columns or
# are constraint clauses that appear inside a column list.
NON_COLUMN_TOKENS = {
    'primary', 'foreign', 'unique', 'check', 'constraint', 'exclude',
    'like', 'inherits', 'partition', 'using',
}

CREATE_TABLE_RE = re.compile(
    r'CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?(?:public\.)?"?([a-z_][a-z0-9_]*)"?\s*\(',
    re.IGNORECASE,
)
ALTER_TABLE_RE = re.compile(
    r'ALTER\s+TABLE\s+(?:IF\s+EXISTS\s+)?(?:ONLY\s+)?(?:public\.)?"?([a-z_][a-z0-9_]*)"?',
    re.IGNORECASE,
)
ADD_COLUMN_RE = re.compile(
    r'ADD\s+COLUMN\s+(?:IF\s+NOT\s+EXISTS\s+)?(?:"?([a-z_][a-z0-9_]*)"?)',
    re.IGNORECASE,
)
ALTER_ADD_RE = re.compile(
    r'ALTER\s+TABLE\s+(?:IF\s+EXISTS\s+)?(?:ONLY\s+)?(?:public\.)?"?([a-z_][a-z0-9_]*)"?'
    r'\s+ADD\s+COLUMN\s+(?:IF\s+NOT\s+EXISTS\s+)?(?:"?([a-z_][a-z0-9_]*)"?)',
    re.IGNORECASE,
)
LINE_COMMENT_RE = re.compile(r'--[^\n]*')


def strip_comments(sql: str) -> str:
    """Remove -- comments and /* */ blocks so their text cannot be parsed."""
    sql = re.sub(r'/\*.*?\*/', '', sql, flags=re.DOTALL)
    return LINE_COMMENT_RE.sub('', sql)


def split_top_level(body: str) -> list[str]:
    """Split a CREATE TABLE body on top-level commas, ignoring nested parens."""
    parts, depth, current, in_str = [], 0, [], False
    for ch in body:
        if ch == "'":
            in_str = not in_str
        if not in_str:
            if ch == '(':
                depth += 1
            elif ch == ')':
                depth -= 1
            elif ch == ',' and depth == 0:
                parts.append(''.join(current))
                current = []
                continue
        current.append(ch)
    if current:
        parts.append(''.join(current))
    return parts


def extract_create_body(sql: str, open_paren_idx: int) -> tuple[str, int]:
    """Return the balanced body of a CREATE TABLE and the index past it."""
    depth, i, in_str = 0, open_paren_idx, False
    start = open_paren_idx + 1
    while i < len(sql):
        ch = sql[i]
        if ch == "'":
            in_str = not in_str
        elif not in_str:
            if ch == '(':
                depth += 1
            elif ch == ')':
                depth -= 1
                if depth == 0:
                    return sql[start:i], i
        i += 1
    return sql[start:], len(sql)


def columns_from_body(body: str) -> set[str]:
    cols: set[str] = set()
    for part in split_top_level(body):
        part = part.strip()
        if not part:
            continue
        first = re.match(r'^"?([a-z_][a-z0-9_]*)"?', part, re.IGNORECASE)
        if not first:
            continue
        name = first.group(1).lower()
        if name in NON_COLUMN_TOKENS:
            continue
        # A column needs a type after its name. The previous test required
        # whitespace in the remainder, which silently discarded every column
        # whose type is a single token — `interest_rate DECIMAL(5,2)`,
        # `file_url TEXT`, `business_id UUID`. Those are real columns, so the
        # check reported tables as shadowed when they were not (loans, brand_assets,
        # requisitions, email_templates, ... all false positives). Constraint
        # clauses are already excluded by NON_COLUMN_TOKENS above.
        if not part.strip()[len(first.group(0)):].strip():
            continue
        cols.add(name)
    return cols


def scan() -> tuple[dict[str, list[tuple[str, set[str]]]], set[tuple[str, str]]]:
    """Return per-table declaration history and every explicitly-added column."""
    declarations: dict[str, list[tuple[str, set[str]]]] = defaultdict(list)
    added: set[tuple[str, str]] = set()

    for fname in sorted(os.listdir(MIGRATIONS)):
        if not fname.endswith('.sql'):
            continue
        path = os.path.join(MIGRATIONS, fname)
        with open(path, 'r', encoding='utf-8', errors='replace') as fh:
            sql = strip_comments(fh.read())

        for m in CREATE_TABLE_RE.finditer(sql):
            table = m.group(1).lower()
            open_idx = sql.index('(', m.end() - 1)
            body, _ = extract_create_body(sql, open_idx)
            declarations[table].append((fname, columns_from_body(body)))

        # An ALTER TABLE may add many columns in one statement
        # (`ALTER TABLE t ADD COLUMN a, ADD COLUMN b, ...`). Scanning with
        # ALTER_ADD_RE alone credits only the first one, which made already
        # repaired tables look shadowed. Walk statement by statement instead and
        # attribute every ADD COLUMN to its own ALTER TABLE target.
        for stmt in sql.split(';'):
            tm = ALTER_TABLE_RE.search(stmt)
            if not tm:
                continue
            table = tm.group(1).lower()
            for cm in ADD_COLUMN_RE.finditer(stmt):
                added.add((table, cm.group(1).lower()))

    return declarations, added


def main() -> int:
    declarations, added = scan()

    shadowed: dict[str, list[str]] = {}
    for table, decls in declarations.items():
        if len(decls) < 2:
            continue
        first_cols = decls[0][1]
        later_cols: set[str] = set()
        for _, cols in decls[1:]:
            later_cols |= cols
        # A column is genuinely shadowed when a later definition introduces it,
        # the first definition lacks it, and no ALTER ever adds it.
        missing = {
            c for c in later_cols
            if c not in first_cols and (table, c) not in added
        }
        if missing:
            shadowed[table] = sorted(missing)

    if '--write-baseline' in sys.argv:
        # Regenerate after a deliberate repair. The baseline records the debt
        # that remains, so the check only ever fails on NEW shadowed columns.
        os.makedirs(os.path.dirname(BASELINE), exist_ok=True)
        with open(BASELINE, 'w') as fh:
            json.dump({'shadowed': shadowed}, fh, indent=2, sort_keys=True)
            fh.write('\n')
        print(f'wrote {os.path.relpath(BASELINE, REPO)}: '
              f'{len(shadowed)} table(s), {sum(len(v) for v in shadowed.values())} column(s)')
        return 0

    known: dict[str, list[str]] = {}
    if os.path.exists(BASELINE):
        with open(BASELINE) as fh:
            known = json.load(fh).get('shadowed', {})

    new_tables = sorted(set(shadowed) - set(known))
    grown = {
        t: sorted(set(shadowed[t]) - set(known.get(t, [])))
        for t in shadowed
        if t in known and set(shadowed[t]) - set(known.get(t, []))
    }
    fixed = sorted(t for t in known if t not in shadowed)

    total_cols = sum(len(v) for v in shadowed.values())
    print(f'Tables declared more than once: {sum(1 for d in declarations.values() if len(d) > 1)}')
    print(f'Tables with shadowed columns:   {len(shadowed)}')
    print(f'Shadowed columns total:         {total_cols}')
    for t in sorted(shadowed):
        print(f'  {t}: {", ".join(shadowed[t])}')

    if fixed:
        print(f'\nRepaired since baseline (update the baseline): {", ".join(fixed)}')

    failed = False
    if new_tables:
        print(f'\nFAIL: new table(s) with shadowed columns: {", ".join(new_tables)}')
        failed = True
    if grown:
        print('\nFAIL: new shadowed columns on known tables:')
        for t, cols in grown.items():
            print(f'  {t}: {", ".join(cols)}')
        failed = True

    if not failed:
        print('\nOK: no new shadowed table definitions.')
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
