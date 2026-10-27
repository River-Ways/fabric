#!/usr/bin/env python3
"""Read-only journey-surface audit: frontend-referenced columns vs the LIVE database.

`verify_production_columns.py` probes live PostgREST and therefore needs a
publishable key. This script reaches the same conclusion straight from the
database catalog using SUPABASE_DB_URL, so it works when only the DB credential
is available (and never depends on a deployed bundle being current).

It reuses that script's extraction logic unchanged, so the two agree on what the
frontend references; only the probe mechanism differs.

Classification per (table, column):
  OK                the column exists live
  DEPLOYMENT_DRIFT  absent live, but a committed migration defines it
                    -> applying the chain fixes it
  SCHEMA_DEFECT     absent live and no migration ever defines it
                    -> the frontend is wrong; a real code defect
  UNKNOWN_TABLE     the table itself is absent from public
                    -> usually a migration not yet applied

Read-only: opens the session with default_transaction_read_only and issues no
DDL/DML.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from verify_production_columns import extract_frontend_columns  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"


def chain_defines(table: str, column: str) -> str | None:
    """Return the migration filename that adds `column` to `table`, if any."""
    if not MIGRATIONS.is_dir():
        return None
    pat = f"{column}"
    for path in sorted(MIGRATIONS.glob("*.sql")):
        text = path.read_text(encoding="utf-8", errors="replace")
        low = text.lower()
        # Cheap pre-filter so we only regex the files that could matter.
        if table.lower() not in low or pat.lower() not in low:
            continue
        # `alter table <t> ... add column [if not exists] <c>` or a create table body.
        import re

        if re.search(
            rf"alter\s+table\s+(?:if\s+exists\s+)?(?:public\.)?{table}\b[\s\S]{{0,4000}}?add\s+column\s+(?:if\s+not\s+exists\s+)?{column}\b",
            low,
        ):
            return path.name
        if re.search(
            rf"create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?{table}\s*\([\s\S]{{0,8000}}?\b{column}\b",
            low,
        ):
            return path.name
    return None


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", dest="json_out", default=None)
    ap.add_argument("--only-missing", action="store_true")
    args = ap.parse_args()

    dsn = os.environ.get("SUPABASE_DB_URL")
    if not dsn:
        print("ERROR: SUPABASE_DB_URL is not set", file=sys.stderr)
        return 2

    import psycopg2

    refs = extract_frontend_columns()

    conn = psycopg2.connect(dsn)
    conn.set_session(readonly=True, autocommit=True)
    cur = conn.cursor()

    cur.execute(
        """select table_name, column_name from information_schema.columns
           where table_schema = 'public'"""
    )
    live: dict[str, set[str]] = defaultdict(set)
    for t, c in cur.fetchall():
        live[t].add(c)

    # Tables that are RPC-return types, not real relations, are excluded.
    cur.execute(
        """select c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
           where n.nspname='public' and c.relkind in ('r','v','m','p','f')"""
    )
    real_tables = {r[0] for r in cur.fetchall()}

    buckets: dict[str, list] = defaultdict(list)
    for table in sorted(refs):
        cols = sorted(refs[table])
        if table not in real_tables:
            for c in cols:
                buckets["UNKNOWN_TABLE"].append({"table": table, "column": c})
            continue
        for c in cols:
            if c in live.get(table, ()):
                buckets["OK"].append({"table": table, "column": c})
                continue
            defined = chain_defines(table, c)
            entry = {"table": table, "column": c, "defined_in": defined}
            buckets["DEPLOYMENT_DRIFT" if defined else "SCHEMA_DEFECT"].append(entry)

    total = sum(len(v) for v in buckets.values())
    print("=== journey-surface column audit (read-only, live DB) ===")
    print(f"frontend references: {total} (table, column) pairs across {len(refs)} tables\n")
    for name in ("OK", "DEPLOYMENT_DRIFT", "SCHEMA_DEFECT", "UNKNOWN_TABLE"):
        print(f"  {name:18} {len(buckets[name])}")

    if buckets["SCHEMA_DEFECT"]:
        print("\n--- SCHEMA_DEFECT (frontend is wrong; real code defect) ---")
        for e in buckets["SCHEMA_DEFECT"]:
            print(f"  {e['table']}.{e['column']}")

    if buckets["DEPLOYMENT_DRIFT"]:
        print("\n--- DEPLOYMENT_DRIFT (migration defines it; needs apply) ---")
        for e in buckets["DEPLOYMENT_DRIFT"]:
            print(f"  {e['table']}.{e['column']}   <- {e['defined_in']}")

    if buckets["UNKNOWN_TABLE"]:
        print("\n--- UNKNOWN_TABLE (absent from public) ---")
        for e in buckets["UNKNOWN_TABLE"]:
            print(f"  {e['table']}.{e['column']}")

    if args.json_out:
        Path(args.json_out).write_text(
            json.dumps({k: v for k, v in buckets.items()}, indent=2), encoding="utf-8"
        )
        print(f"\nevidence: {args.json_out}")

    return 1 if (buckets["SCHEMA_DEFECT"] or buckets["DEPLOYMENT_DRIFT"]) else 0


if __name__ == "__main__":
    raise SystemExit(main())
