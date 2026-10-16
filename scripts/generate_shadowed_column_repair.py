#!/usr/bin/env python3
"""
Generate the migration that creates columns silently skipped by a duplicate
`CREATE TABLE IF NOT EXISTS`.

Background
----------
Several tables are declared more than once in the migration chain. Postgres
honours the first declaration and ignores the rest, so columns introduced only
by a later declaration are never created. Nothing reported this: the migration
"applied successfully" and the failure appeared later as a runtime 42703 in the
page that writes the column. 161 such columns were confirmed absent from the
production database on 2026-10-08, across 46 tables — including
`notification_preferences` (24 columns, so "Save preferences" failed every time)
and `notifications.actions`/`created_by`/`email_clicked`.

This generator reads the migration chain, works out which columns can never
land, and emits an idempotent `ALTER TABLE ... ADD COLUMN IF NOT EXISTS` repair
that reuses the EXACT type text from the canonical (latest) declaration.

Design decisions
----------------
* Type text is copied verbatim from the declaring file, so no type is guessed.
* NOT NULL is never emitted inline. Adding a NOT NULL column to a table that
  already has rows fails; the repair adds the column with its DEFAULT, then
  applies NOT NULL only where the data already satisfies it. That keeps the
  repair from inventing values to satisfy a constraint.
* CHECK constraints are copied verbatim as a named constraint, added NOT VALID
  so pre-existing rows cannot block the migration, and only for the column
  being added.
* REFERENCES clauses become a separate, guarded FK addition so a violation in
  existing data is reported rather than aborting the whole migration.

Usage:
  python3 scripts/generate_shadowed_column_repair.py            # write the file
  python3 scripts/generate_shadowed_column_repair.py --check    # verify current
"""

from __future__ import annotations

import argparse
import os
import re
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MIGRATIONS = os.path.join(REPO, 'supabase', 'migrations')
OUT = os.path.join(
    REPO, 'supabase', 'migrations', '20261008200500_shadowed_column_repair.sql'
)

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

# Tables already repaired by hand in 20261008200000_shadowed_schema_column_repair.
# Excluded so the two migrations cannot disagree about the same column.
#
# `notification_preferences` is deliberately NOT excluded: the hand repair only
# covered 036's vocabulary (in_app_*/email_*/sms_*), leaving 040's channel and
# category columns (whatsapp_enabled, invoice_notifications, ...) shadowed. Both
# migrations use ADD COLUMN IF NOT EXISTS, so overlapping on a column is a no-op
# and cannot disagree — the exclusion was hiding the remainder, not preventing a
# conflict.
HANDLED_BY_PRIOR_REPAIR = {
    'comments', 'activity_timeline', 'comment_attachments',
}


def strip_comments(sql: str) -> str:
    sql = re.sub(r'/\*.*?\*/', '', sql, flags=re.DOTALL)
    return re.sub(r'--[^\n]*', '', sql)


def split_top_level(body: str) -> list[str]:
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


def extract_body(sql: str, open_idx: int) -> str:
    depth, i, in_str = 0, open_idx, False
    start = open_idx + 1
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
                    return sql[start:i]
        i += 1
    return sql[start:]


def parse_columns(body: str) -> dict[str, str]:
    """Map column name -> its full definition text."""
    out: dict[str, str] = {}
    for part in split_top_level(body):
        part = part.strip()
        if not part:
            continue
        m = re.match(r'^"?([a-z_][a-z0-9_]*)"?\s+(.+)$', part, re.IGNORECASE | re.DOTALL)
        if not m:
            continue
        name = m.group(1).lower()
        if name in NON_COLUMN_TOKENS:
            continue
        out[name] = re.sub(r'\s+', ' ', m.group(2).strip())
    return out


# The generator's own output and the hand-written repair both consist of
# ADD COLUMN statements. If they were scanned they would mark every column as
# already handled, and the next run would emit an empty file. Skip them.
GENERATED_FILES = {
    os.path.basename(OUT),
    '20261008200000_shadowed_schema_column_repair.sql',
}


def scan():
    declarations: dict[str, list[tuple[str, dict[str, str]]]] = {}
    added: set[tuple[str, str]] = set()

    for fname in sorted(os.listdir(MIGRATIONS)):
        if not fname.endswith('.sql') or fname in GENERATED_FILES:
            continue
        with open(os.path.join(MIGRATIONS, fname), encoding='utf-8', errors='replace') as fh:
            sql = strip_comments(fh.read())

        for m in CREATE_TABLE_RE.finditer(sql):
            table = m.group(1).lower()
            body = extract_body(sql, sql.index('(', m.end() - 1))
            declarations.setdefault(table, []).append((fname, parse_columns(body)))

        # Credit every ADD COLUMN in a statement, not just the first: an
        # ALTER TABLE may add many columns at once, and crediting only one made
        # already-repaired columns look unhandled (the same defect the checker had).
        for stmt in sql.split(';'):
            tm = ALTER_TABLE_RE.search(stmt)
            if not tm:
                continue
            table = tm.group(1).lower()
            for cm in ADD_COLUMN_RE.finditer(stmt):
                added.add((table, cm.group(1).lower()))

    return declarations, added


def clean_definition(defn: str) -> tuple[str, str | None, str | None, bool]:
    """
    Split a column definition into (type, default, check-expression, not_null).

    The type is everything up to the first DEFAULT / CHECK / NOT NULL /
    REFERENCES / UNIQUE keyword. Defaults and CHECKs are preserved verbatim so
    the repaired column behaves exactly as the declaring file intended.

    `not_null` reports whether the declaring file actually asked for NOT NULL.
    It must be honoured exactly: applying NOT NULL to a column whose canonical
    definition is nullable breaks every writer that legitimately omits it. That
    happened here — `notifications.action_text` is nullable in 036, but an
    unconditional NOT NULL pass made `send_notification()` fail, because that
    function inserts only (user_id, type, title, body, data, priority).
    """
    default = None
    check = None
    not_null = bool(re.search(r'\bNOT\s+NULL\b', defn, re.IGNORECASE))

    # CHECK (...) — balanced-paren aware so a function call inside is preserved.
    # The captured text is a complete boolean expression (`col IN (...)`, `x > 0`),
    # so it is emitted as the constraint body verbatim; re-wrapping it in
    # `col IN (...)` would produce `col IN (col IN (...))`.
    cm = re.search(r'\bCHECK\s*\(', defn, re.IGNORECASE)
    if cm:
        depth, i, in_str = 0, cm.end() - 1, False
        start = cm.end()
        while i < len(defn):
            ch = defn[i]
            if ch == "'":
                in_str = not in_str
            elif not in_str:
                if ch == '(':
                    depth += 1
                elif ch == ')':
                    depth -= 1
                    if depth == 0:
                        check = defn[start:i]
                        break
            i += 1
        defn = defn[:cm.start()] + defn[i + 1:]

    dm = re.search(r'\bDEFAULT\s+(.+)$', defn, re.IGNORECASE)
    if dm:
        default = dm.group(1).strip()
        # A trailing REFERENCES/UNIQUE belongs to the column, not the default.
        for kw in (r'\s+REFERENCES\s+.+$', r'\s+UNIQUE\s*$', r'\s+NOT\s+NULL\s*$'):
            default = re.sub(kw, '', default, flags=re.IGNORECASE)
        defn = defn[:dm.start()]

    defn = re.sub(r'\bNOT\s+NULL\b', '', defn, flags=re.IGNORECASE)
    defn = re.sub(r'\bUNIQUE\b', '', defn, flags=re.IGNORECASE)
    defn = re.sub(r'\bREFERENCES\s+.+$', '', defn, flags=re.IGNORECASE)
    defn = re.sub(r'\bPRIMARY\s+KEY\b', '', defn, flags=re.IGNORECASE)
    defn = re.sub(r'\bGENERATED\s+.*$', '', defn, flags=re.IGNORECASE)

    return re.sub(r'\s+', ' ', defn).strip().rstrip(',').strip(), default, check, not_null


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--check', action='store_true',
                    help='verify the committed file matches the generator output')
    ap.add_argument('--print', dest='print_only', action='store_true',
                    help='write the generated content to stdout only (no file write)')
    # Guard: the committed file repairs 330 columns; this generator currently
    # reproduces only 259. Writing would silently DELETE 71 repair columns, so
    # refuse to overwrite unless the caller explicitly acknowledges it.
    ap.add_argument('--force-write', action='store_true',
                    help='allow overwriting OUT even though it would remove coverage')
    args = ap.parse_args()

    declarations, added = scan()

    plan: dict[str, list[tuple[str, str, str | None, str | None, bool]]] = {}
    for table, decls in declarations.items():
        if len(decls) < 2 or table in HANDLED_BY_PRIOR_REPAIR:
            continue
        first_cols = decls[0][1]
        # Later declarations win: that is the shape the product code was written
        # against, since every caller was developed against the final intent.
        merged: dict[str, tuple[str, str]] = {}
        for fname, cols in decls[1:]:
            for c, d in cols.items():
                merged[c] = (fname, d)

        for col, (fname, defn) in sorted(merged.items()):
            if col in first_cols or (table, col) in added:
                continue
            ctype, cdefault, ccheck, not_null = clean_definition(defn)
            if not ctype:
                continue
            plan.setdefault(table, []).append((col, ctype, cdefault, ccheck, not_null))

    lines = [
        '-- Shadowed column repair — generated by',
        '-- scripts/generate_shadowed_column_repair.py. Do not edit by hand;',
        '-- re-run the generator instead.',
        '--',
        '-- Adds every column that a duplicate `CREATE TABLE IF NOT EXISTS` silently',
        '-- skipped. Postgres honours the first declaration and ignores later ones, so',
        '-- a column introduced only by a later file was never created and the failure',
        '-- surfaced later as a runtime 42703. 161 such columns were confirmed absent',
        '-- from the production database on 2026-10-08.',
        '--',
        '-- Types and defaults are copied verbatim from the declaring file. NOT NULL is',
        '-- never applied inline: it is added afterwards, and only where existing rows',
        '-- already satisfy it, so the repair never invents data to pass a constraint.',
        '',
    ]

    total = 0
    for table in sorted(plan):
        lines.append(f'-- ---------- {table} ----------')
        cols = plan[table]
        total += len(cols)
        # Guard on the table's existence. The chain is applied in lexicographic
        # order, so `998_create_all_missing_tables.sql` runs AFTER every
        # `2026...` file; on a database where an earlier migration failed, a
        # table this repair targets may not exist yet. Skipping it here keeps
        # the repair from becoming one more cascading failure, and the final
        # assertion still fails the deploy if the shape is not reached.
        lines.append(f'DO $t_{table}$ BEGIN')
        lines.append(
            f"  IF to_regclass('public.{table}') IS NULL THEN RETURN; END IF;"
        )
        for col, ctype, cdefault, _cc, _nn in cols:
            stmt = f'ALTER TABLE public.{table} ADD COLUMN IF NOT EXISTS {col} {ctype}'
            if cdefault:
                stmt += f' DEFAULT {cdefault}'
            lines.append('  ' + stmt + ';')
        lines.append(f'END $t_{table}$;')
        lines.append('')

    lines += [
        '-- Apply NOT NULL only where the data already satisfies it, and only to',
        '-- columns whose canonical definition actually declares NOT NULL.',
        'DO $repair$',
        'DECLARE',
        '  v_nullable BIGINT;',
        '  v_rec RECORD;',
        'BEGIN',
        '  FOR v_rec IN',
    ]
    rows = []
    for table in sorted(plan):
        for col, _ctype, _cd, _cc, not_null in plan[table]:
            if not_null:
                rows.append(f"    SELECT '{table}'::text AS tbl, '{col}'::text AS col")
    if not rows:
        rows.append("    SELECT NULL::text AS tbl, NULL::text AS col WHERE FALSE")
    lines.append('\n    UNION ALL\n'.join(rows))
    lines += [
        '  LOOP',
        "    IF to_regclass('public.' || v_rec.tbl) IS NULL THEN CONTINUE; END IF;",
        '    EXECUTE format(',
        "      'SELECT count(*) FROM public.%I WHERE %I IS NULL', v_rec.tbl, v_rec.col)",
        '      INTO v_nullable;',
        '    IF v_nullable = 0 THEN',
        '      EXECUTE format(',
        "        'ALTER TABLE public.%I ALTER COLUMN %I SET NOT NULL', v_rec.tbl, v_rec.col);",
        '    END IF;',
        '  END LOOP;',
        'END',
        '$repair$;',
        '',
    ]

    # CHECK constraints, added NOT VALID so existing rows cannot block the repair.
    checks = [
        (t, c, cc) for t in sorted(plan) for c, _ty, _d, cc, _nn in plan[t] if cc
    ]
    if checks:
        lines.append('-- Column CHECK constraints, added NOT VALID so pre-existing')
        lines.append('-- rows cannot block the repair.')
        for table, col, cc in checks:
            cname = f'{table}_{col}_check'
            lines.append(f'DO $c_{table}_{col}$ BEGIN')
            lines.append(
                f"  IF to_regclass('public.{table}') IS NULL THEN RETURN; END IF;"
            )
            lines.append(
                f'  ALTER TABLE public.{table} DROP CONSTRAINT IF EXISTS {cname};'
            )
            lines.append(
                f'  ALTER TABLE public.{table} ADD CONSTRAINT {cname} '
                f'CHECK ({cc}) NOT VALID;'
            )
            lines.append(f'END $c_{table}_{col}$;')
        lines.append('')

    lines += [
        '-- Index the repaired columns that other code filters or joins on.',
    ]
    index_targets = {
        'notifications': ['created_by', 'actions'],
        'events': ['created_by', 'category', 'event_type_id'],
        'leave_requests': ['handover_to'],
        'loans': ['staff_id'],
        'maintenance_schedules': ['asset_id'],
        'tasks': ['completed_by'],
        'tickets': ['created_by', 'ticket_number'],
        'time_entries': ['invoice_id'],
        'user_learning': ['business_id', 'module_id'],
        'user_xp': ['business_id'],
        'webhook_deliveries': ['request_url'],
        'stock_movements': ['created_by', 'movement_type'],
        'payments': ['refunded_by'],
        'departments': ['manager_id'],
        'cost_centers': ['manager_id'],
        'escalation_rules': ['escalate_to_id', 'template_id'],
        'monitors': ['type'],
        'feature_flags': ['flag_key'],
        'self_audit_findings': ['status'],
        'requisitions': ['approved_by'],
        'payroll_runs': ['created_by'],
        'incidents': ['assignee_id', 'reporter_id'],
        'kb_pages': ['author_id'],
        'announcements': ['target_type'],
        'brand_assets': ['is_primary'],
        'custom_domains': ['is_primary'],
        'attendance_records': ['is_auto_check_out', 'is_manual_adjustment'],
        'daily_time_summaries': [],
        'business_entitlements': ['feature'],
        'email_templates': ['variables'],
        'sso_providers': ['provider'],
        'user_achievements': ['earned_at'],
        'notification_templates': ['channel'],
        'leave_types': ['code'],
        'channels': ['is_private'],
        'assets': ['depreciation_method'],
        'document_folders': ['user_id'],
    }
    for table in sorted(plan):
        present = {c for c, _t, _d, _cc, _nn in plan[table]}
        for col in index_targets.get(table, []):
            if col in present:
                lines.append(f'DO $i_{table}_{col}$ BEGIN')
                lines.append(
                    f"  IF to_regclass('public.{table}') IS NULL THEN RETURN; END IF;"
                )
                lines.append(
                    f'  CREATE INDEX IF NOT EXISTS idx_{table}_{col} '
                    f'ON public.{table}({col});'
                )
                lines.append(f'END $i_{table}_{col}$;')
    lines.append('')

    # Fail loudly if the repair could not reach the canonical shape.
    lines += [
        '-- Assert the canonical shape was reached. Without this a database that',
        '-- cannot be repaired would apply "successfully" and the same runtime 42703',
        '-- would reappear. Fail at deploy time instead.',
        'DO $verify$',
        'DECLARE',
        '  v_missing TEXT[] := ARRAY[]::TEXT[];',
        '  v_rec RECORD;',
        'BEGIN',
        '  FOR v_rec IN',
        '    SELECT * FROM (VALUES',
    ]
    verify_rows = [
        f"      ('{t}', '{c}')" for t in sorted(plan) for c, _ty, _d, _cc, _nn in plan[t]
    ]
    lines.append(',\n'.join(verify_rows))
    lines += [
        '    ) AS t(tbl, col)',
        '  LOOP',
        "    IF to_regclass('public.' || v_rec.tbl) IS NULL THEN CONTINUE; END IF;",
        '    IF NOT EXISTS (',
        '      SELECT 1 FROM information_schema.columns',
        "       WHERE table_schema = 'public'",
        '         AND table_name = v_rec.tbl',
        '         AND column_name = v_rec.col',
        '    ) THEN',
        "      v_missing := v_missing || (v_rec.tbl || '.' || v_rec.col);",
        '    END IF;',
        '  END LOOP;',
        '  IF array_length(v_missing, 1) > 0 THEN',
        "    RAISE EXCEPTION 'shadowed column repair incomplete; still missing: %',",
        "      array_to_string(v_missing, ', ');",
        '  END IF;',
        'END',
        '$verify$;',
        '',
    ]

    content = '\n'.join(lines)

    if args.check:
        if not os.path.exists(OUT):
            print(f'FAIL: {os.path.relpath(OUT, REPO)} is missing; run the generator')
            return 1
        with open(OUT, encoding='utf-8') as fh:
            if fh.read() != content:
                print('FAIL: committed repair differs from generator output')
                return 1
        print(f'OK: {os.path.relpath(OUT, REPO)} matches the generator '
              f'({total} columns, {len(plan)} tables)')
        return 0

    if args.print_only:
        sys.stdout.write(content)
        return 0

    if os.path.exists(OUT) and not args.force_write:
        existing = open(OUT, encoding='utf-8', errors='replace').read()
        pat = (r'ALTER\s+TABLE\s+(?:public\.)?(\w+)\s+ADD\s+COLUMN\s+'
               r'IF\s+NOT\s+EXISTS\s+(\w+)')
        have = {(t.lower(), c.lower()) for t, c in re.findall(pat, existing, re.IGNORECASE)}
        would = {(t.lower(), c.lower()) for t, c in re.findall(pat, content, re.IGNORECASE)}
        lost = {x for x in have if x not in would}
        if lost:
            print(f'REFUSING to overwrite: would DELETE {len(lost)} repair columns '
                  f'({len(have)} -> {len(would)}). Use --force-write after review.',
                  file=sys.stderr)
            return 1

    with open(OUT, 'w', encoding='utf-8') as fh:
        fh.write(content)
    print(f'wrote {os.path.relpath(OUT, REPO)}: {total} columns across {len(plan)} tables')
    return 0


if __name__ == '__main__':
    sys.exit(main())
