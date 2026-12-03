#!/usr/bin/env python3
"""Probe every committed contract object against a live database. Read-only.

Compares supabase/contract/production_contract.json against pg_catalog so that
presence/absence is measured per object rather than inferred from
supabase_migrations.schema_migrations. That tracker is sparse (it records only
CLI-applied versions and omits some entirely), so it cannot bound what has been
applied — see docs/operations/PRODUCTION_MIGRATION_EVIDENCE_2026-12-03.md.

Presence is checked by name, leniently: a function present under any signature
counts as present. This under-reports absence; it never over-reports it.

Usage:
    SUPABASE_DB_URL=postgres://... python3 scripts/probe_production_contract_objects.py
    SUPABASE_DB_URL=... python3 scripts/probe_production_contract_objects.py --json out.json

Exit codes: 0 = every contract object present, 1 = objects absent, 2 = usage/config error.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

MANIFEST = Path("supabase/contract/production_contract.json")


def load_manifest(path: Path) -> dict[str, list[str]]:
    if not path.exists():
        sys.exit(f"manifest not found: {path} (run scripts/generate_contract_manifest.py)")
    data = json.loads(path.read_text(encoding="utf-8"))
    groups: dict[str, set[str]] = {"table": set(), "view": set(), "function": set(), "bucket": set()}
    for obj in data["objects"]:
        kind = obj["kind"]
        if kind in groups:
            groups[kind].add(obj["name"])
    return {k: sorted(v) for k, v in groups.items()}


def probe(dsn: str, groups: dict[str, list[str]]) -> dict[str, list[str]]:
    import psycopg

    with psycopg.connect(dsn, connect_timeout=20) as conn:
        conn.read_only = True
        with conn.cursor() as cur:
            cur.execute("SET statement_timeout = '60s'")

            def present_relations(names: list[str], relkinds: list[str]) -> set[str]:
                if not names:
                    return set()
                cur.execute(
                    """
                    select c.relname
                      from pg_class c
                      join pg_namespace n on n.oid = c.relnamespace
                     where n.nspname = 'public'
                       and c.relkind = any(%s)
                       and c.relname = any(%s)
                    """,
                    (relkinds, names),
                )
                return {r[0] for r in cur.fetchall()}

            have_tables = present_relations(groups["table"], ["r", "p"])
            have_views = present_relations(groups["view"], ["v", "m"])

            have_funcs: set[str] = set()
            if groups["function"]:
                cur.execute(
                    """
                    select distinct p.proname
                      from pg_proc p
                      join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'public' and p.proname = any(%s)
                    """,
                    (groups["function"],),
                )
                have_funcs = {r[0] for r in cur.fetchall()}

            have_buckets: set[str] = set()
            if groups["bucket"]:
                cur.execute("select to_regclass('storage.buckets') is not null")
                if cur.fetchone()[0]:
                    cur.execute(
                        "select id from storage.buckets where id = any(%s)",
                        (groups["bucket"],),
                    )
                    have_buckets = {r[0] for r in cur.fetchall()}

    return {
        "tables": [n for n in groups["table"] if n not in have_tables],
        "views": [n for n in groups["view"] if n not in have_views],
        "functions": [n for n in groups["function"] if n not in have_funcs],
        "buckets": [n for n in groups["bucket"] if n not in have_buckets],
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", help="write the absent-object map to this path")
    args = ap.parse_args()

    dsn = os.environ.get("SUPABASE_DB_URL")
    if not dsn:
        print("SUPABASE_DB_URL is not set", file=sys.stderr)
        return 2

    groups = load_manifest(MANIFEST)
    total = sum(len(v) for v in groups.values())
    print(f"contract objects: {total} "
          f"(tables={len(groups['table'])} views={len(groups['view'])} "
          f"functions={len(groups['function'])} buckets={len(groups['bucket'])})")

    missing = probe(dsn, groups)
    absent = sum(len(v) for v in missing.values())
    print(f"\npresent: {total - absent}   absent: {absent}\n")

    for kind, names in missing.items():
        if not names:
            print(f"  {kind}: all present")
            continue
        print(f"  {kind} ABSENT ({len(names)}):")
        for n in names:
            print("     -", n)

    if args.json:
        Path(args.json).write_text(json.dumps(missing, indent=2) + "\n", encoding="utf-8")
        print(f"\nwrote {args.json}")

    return 1 if absent else 0


if __name__ == "__main__":
    raise SystemExit(main())
