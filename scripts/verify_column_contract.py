#!/usr/bin/env python3
"""Column-level contract verification.

The object-level contract in production_contract.json records tables by NAME
only: 543 table entries, none carrying a `columns` key. That is why a fresh
install can report 1217/1217 while differing from production on hundreds of
columns, and why the reviewed convergence plan passes its own check while
depending on columns production does not have.

This tool closes that gap. It records the column shape of every public table and
can verify any target database against it.

Two directions matter, and they fail differently:

  missing  - a column the contract requires is absent from the target.
             A migration that references it will abort, or worse, a NOT NULL
             guard silently stops applying. This is the direction that broke the
             bounded apply set.

  extra    - a column the target has that the contract does not know about.
             Usually survivable, but it means the contract is incomplete, and
             data-bearing columns the chain never declares can be lost by a
             rebuild.

Usage:

  # capture the contract from a database (use a read-only connection)
  python3 scripts/verify_column_contract.py capture --url "$DB_URL" \\
      --out supabase/contract/production_columns.json

  # verify a database against a captured contract
  python3 scripts/verify_column_contract.py verify --url "$DB_URL" \\
      --contract supabase/contract/production_columns.json

Exit codes: 0 pass, 1 drift detected, 2 usage or connection error.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

CONTRACT_VERSION = 1

COLUMN_QUERY = """
SELECT table_name, column_name, data_type, is_nullable, coalesce(column_default, '')
FROM information_schema.columns
WHERE table_schema = 'public'
ORDER BY table_name, column_name
"""


def connect(url: str):
    try:
        import psycopg
    except ImportError:
        print("psycopg is required: pip install 'psycopg[binary]'", file=sys.stderr)
        raise SystemExit(2)
    return psycopg.connect(url)


def read_columns(url: str) -> dict[str, dict[str, dict[str, str]]]:
    """Return {table: {column: {type, nullable, default}}} for public tables."""
    out: dict[str, dict[str, dict[str, str]]] = {}
    with connect(url) as conn:
        conn.execute("SET default_transaction_read_only = on")
        with conn.cursor() as cur:
            cur.execute(COLUMN_QUERY)
            for table, column, dtype, nullable, default in cur.fetchall():
                out.setdefault(table, {})[column] = {
                    "type": dtype,
                    "nullable": nullable,
                    "default": default,
                }
    return out


def capture(args) -> int:
    columns = read_columns(args.url)
    payload = {
        "version": CONTRACT_VERSION,
        "source": args.source or "unspecified",
        "tables": columns,
        "counts": {
            "tables": len(columns),
            "columns": sum(len(c) for c in columns.values()),
        },
    }
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, indent=1, sort_keys=True) + "\n")
    print(f"captured {payload['counts']['tables']} tables, "
          f"{payload['counts']['columns']} columns -> {out}")
    return 0


def verify(args) -> int:
    contract = json.loads(Path(args.contract).read_text())
    expected: dict[str, dict[str, dict[str, str]]] = contract["tables"]
    actual = read_columns(args.url)

    missing: list[tuple[str, str]] = []
    for table, cols in expected.items():
        if table not in actual:
            # A whole missing table is reported once per column so the count is
            # honest, but the table itself is named.
            for column in cols:
                missing.append((table, column))
            continue
        for column in cols:
            if column not in actual[table]:
                missing.append((table, column))

    extra: list[tuple[str, str]] = []
    for table, cols in actual.items():
        if table not in expected:
            for column in cols:
                extra.append((table, column))
            continue
        for column in cols:
            if column not in expected[table]:
                extra.append((table, column))

    print("=" * 74)
    print("COLUMN-LEVEL CONTRACT VERIFICATION")
    print(f"  contract : {args.contract} "
          f"({contract['counts']['tables']} tables, {contract['counts']['columns']} columns)")
    print(f"  target   : {len(actual)} tables, "
          f"{sum(len(c) for c in actual.values())} columns")
    print("=" * 74)
    print(f"  missing (contract requires, target lacks) : {len(missing)}")
    print(f"  extra   (target has, contract unknown)    : {len(extra)}")

    if missing:
        print("\n  MISSING COLUMNS (first 25):")
        for table, column in missing[:25]:
            print(f"    {table}.{column}")
        if len(missing) > 25:
            print(f"    ... and {len(missing) - 25} more")

    if extra and args.show_extra:
        print("\n  EXTRA COLUMNS (first 25):")
        for table, column in extra[:25]:
            print(f"    {table}.{column}")
        if len(extra) > 25:
            print(f"    ... and {len(extra) - 25} more")

    if args.out:
        Path(args.out).write_text(json.dumps(
            {
                "missing": [f"{t}.{c}" for t, c in missing],
                "extra": [f"{t}.{c}" for t, c in extra],
                "contract": args.contract,
            },
            indent=1,
        ) + "\n")

    if missing:
        print("\nVERDICT: FAIL - the target does not satisfy the column contract.")
        return 1
    print("\nVERDICT: PASS - no required column is missing.")
    return 0


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    cap = sub.add_parser("capture", help="capture a column contract from a database")
    cap.add_argument("--url", required=True)
    cap.add_argument("--out", required=True)
    cap.add_argument("--source", default=None)
    cap.set_defaults(func=capture)

    ver = sub.add_parser("verify", help="verify a database against a contract")
    ver.add_argument("--url", required=True)
    ver.add_argument("--contract", required=True)
    ver.add_argument("--out", default=None)
    ver.add_argument("--show-extra", action="store_true")
    ver.set_defaults(func=verify)

    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
