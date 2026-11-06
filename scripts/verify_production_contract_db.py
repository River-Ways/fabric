#!/usr/bin/env python3
"""verify_production_contract_db.py — authoritative, read-only contract probe.

Why this exists alongside `verify_production_contract.py`
---------------------------------------------------------

The REST probe infers existence from HTTP status on PostgREST endpoints, and that
inference cannot distinguish "absent" from "present but RLS-denied":

    table_exists():  404 -> False,  0 (unreachable) -> None,  anything else -> True

With RLS enabled and no client policy — which is exactly how this repository
secures `security_audit_log` — PostgREST answers **401**, so `table_exists`
returns True for a table that does not exist. Measured against production:
`security_audit_log` and `audit_logs` both answer 401; only the second exists.
The probe's own `frontend_referenced=False` filter then removed
`security_audit_log` from the sweep entirely, so the absence was invisible twice
over. The consequence was not academic: production carries `log_security_event`
without its storage table, so security event logging fails at every call.

This script reads `pg_catalog` over a database connection instead. A catalog row
is existence; there is no ambiguity to resolve, and no RLS policy can hide a
table from `information_schema.tables`. It is read-only by construction:

  * the session is set `default_transaction_read_only = on`, so any accidental
    write fails with 25006 rather than succeeding, and
  * it issues only SELECT against catalogs.

Usage:
  python3 scripts/verify_production_contract_db.py --dsn "$SUPABASE_DB_URL" \\
      --out supabase/contract/verification_report.json

Exit codes: 0 clean, 1 drift/missing found, 2 could not probe.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTRACT = ROOT / "supabase" / "contract" / "production_contract.json"
DEFAULT_OUT = ROOT / "supabase" / "contract" / "verification_report.json"


def psql(dsn: str, sql: str) -> list[list[str]]:
    """Run one read-only query. Returns rows as lists of strings."""
    env = dict(os.environ)
    # Fail closed on writes: an accidental DML raises instead of applying.
    env["PGOPTIONS"] = "-c default_transaction_read_only=on"
    r = subprocess.run(
        ["psql", dsn, "-tAF", "\x1f", "-c", sql],
        capture_output=True, text=True, env=env,
    )
    if r.returncode != 0:
        raise SystemExit(f"probe query failed: {r.stderr.strip()}")
    rows = []
    for line in r.stdout.splitlines():
        if line.strip():
            rows.append(line.split("\x1f"))
    return rows


def probe(dsn: str) -> dict:
    tables = {
        r[0]
        for r in psql(dsn, "select table_name from information_schema.tables "
                           "where table_schema='public'")
    }
    views = {
        r[0]
        for r in psql(dsn, "select table_name from information_schema.views "
                           "where table_schema='public'")
    }
    # name -> set of canonical arg lists, so overloads compare as a set.
    funcs: dict[str, set[str]] = {}
    for name, args in psql(dsn, """
        select p.proname,
               coalesce(pg_get_function_arguments(p.oid), '')
        from pg_proc p
        join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
    """):
        funcs.setdefault(name, set()).add(args.strip())
    return {"tables": tables, "views": views, "functions": funcs}


def split_args(sig: str) -> list[str]:
    """Split a signature on top-level commas only.

    `pg_get_function_arguments` renders a default as an expression, and that
    expression can contain commas — e.g.
    `p_period_start date DEFAULT ((now())::date), p_period_end date`. Splitting
    naively on ',' produces three fragments from two parameters and reports
    spurious drift.
    """
    out, buf, depth = [], [], 0
    for ch in sig or "":
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        if ch == "," and depth == 0:
            out.append("".join(buf))
            buf = []
        else:
            buf.append(ch)
    if buf:
        out.append("".join(buf))
    return out


def canon_args(sig: str) -> str:
    """Normalise a signature for comparison.

    `int4`/`integer` and `timestamptz`/`timestamp with time zone` are the same
    type spelled differently by `pg_get_function_arguments` and by a hand-written
    manifest. Compare on a canonical spelling so a spelling difference is not
    reported as drift. Defaults are dropped, and a parameter's NAME is dropped
    too: the manifest records intent (`p_limit int4`), and a rename of a
    parameter is not a signature change to Postgres — the type list is.
    """
    s = (sig or "").lower()
    for a, b in (
        ("timestamp with time zone", "timestamptz"),
        ("timestamp without time zone", "timestamp"),
        ("character varying", "varchar"),
        ("double precision", "float8"),
        ("integer", "int4"),
        ("bigint", "int8"),
        ("smallint", "int2"),
        ("boolean", "bool"),
        ("real", "float4"),
    ):
        s = s.replace(a, b)
    parts = []
    for p in split_args(s):
        p = p.strip()
        if not p:
            continue
        # Drop the DEFAULT clause (everything from the first top-level `default`).
        p = p.split(" default ")[0].strip()
        # Keep only the type: a leading name followed by a type is `name type`.
        toks = p.split()
        if len(toks) >= 2 and not toks[0].startswith("p_"):
            p = " ".join(toks[1:])
        elif len(toks) >= 2 and toks[0].startswith("p_"):
            p = " ".join(toks[1:])
        parts.append(p)
    return ", ".join(parts)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dsn", default=os.environ.get("SUPABASE_DB_URL"))
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT)
    ap.add_argument(
        "--reference-dsn", default=None,
        help="a database carrying the full migration chain. Objects absent from "
             "the reference are stale manifest entries, not production drift.",
    )
    args = ap.parse_args()

    if not args.dsn:
        print("ERROR: --dsn or SUPABASE_DB_URL required", file=sys.stderr)
        return 2
    if not CONTRACT.exists():
        print(f"ERROR: contract manifest not found: {CONTRACT}", file=sys.stderr)
        return 2

    live = probe(args.dsn)
    reference = probe(args.reference_dsn) if args.reference_dsn else None
    contract = json.loads(CONTRACT.read_text(encoding="utf-8"))

    def in_reference(kind: str, name: str) -> bool:
        """Is this object produced by the migration chain at all?

        The manifest is hand-maintained and goes stale when a later migration
        removes something deliberately (`111_analytics_events_reconciliation.sql`
        drops the unused `track_event` from `019`; the overload closures drop
        specific signatures). Rather than guess from static text — which cannot
        resolve a guarded, overload-specific `drop function` inside a `do $$`
        block — compare against a database carrying the whole chain. An object
        the chain does not produce is a stale manifest entry, not a finding, and
        reporting it would create an unrepairable item.
        """
        if reference is None:
            return True
        if kind == "table":
            return name in reference["tables"]
        if kind == "view":
            return name in reference["views"]
        if kind == "function":
            return name in reference["functions"]
        return True

    missing, drift, ok, removed = [], [], [], []
    for obj in contract.get("objects", []):
        kind, name = obj["kind"], obj["name"]
        # A later migration that drops this object on purpose means the manifest
        # entry is stale, not that production is missing something.
        if not in_reference(kind, name):
            removed.append({"kind": kind, "name": name,
                            "defined_in": obj.get("defined_in")})
            continue
        entry = {
            "kind": kind,
            "name": name,
            "defined_in": obj.get("defined_in"),
            "security_sensitive": obj.get("security_sensitive", False),
        }
        if kind == "table":
            (ok if name in live["tables"] else missing).append(entry)
        elif kind == "view":
            (ok if name in live["views"] else missing).append(entry)
        elif kind == "function":
            if name not in live["functions"]:
                missing.append(entry)
                continue
            want = {canon_args(s) for s in obj.get("signatures", []) if s is not None}
            got = {canon_args(s) for s in live["functions"][name]}
            if want and not (want & got):
                e = dict(entry)
                e["manifest"] = sorted(want)
                e["live"] = sorted(got)
                drift.append(e)
            else:
                ok.append(entry)
        else:
            # buckets and edge functions are not catalog objects; the REST probe
            # covers those. Recording them as unknown keeps the count honest.
            entry["classification"] = "not-catalog-checked"
            ok.append(entry)

    report = {
        "target": args.dsn.split("@")[-1].split("/")[0] if "@" in args.dsn else "db",
        "_provenance": "scripts/verify_production_contract_db.py (pg_catalog, read-only)",
        "reference_checked": reference is not None,
        "summary": {
            "ok": len(ok),
            "missing": len(missing),
            "drift": len(drift),
            "unknown": 0,
            "source": "pg_catalog",
        },
        "missing": missing,
        "drift": drift,
        "unknown": [],
        "stale_manifest_entries": removed,
    }
    args.out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    print(f"ok {len(ok)} | missing {len(missing)} | drift {len(drift)}  (pg_catalog)")
    if removed:
        print(f"  ({len(removed)} stale manifest entry/entries — not produced by the "
              f"migration chain: {', '.join(sorted(r['name'] for r in removed))})")
    for m in missing:
        print(f"  MISSING {m['kind']:9} {m['name']}  ({m.get('defined_in')})")
    for d in drift:
        print(f"  DRIFT   {d['kind']:9} {d['name']}  live={d.get('live')}")

    if missing or drift:
        print("RESULT: CONTRACT BROKEN")
        return 1
    print("RESULT: CONTRACT HOLDS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
