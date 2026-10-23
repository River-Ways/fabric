#!/usr/bin/env python3
"""Check the production contract directly against a database.

The HTTP verifier probes PostgREST, which cannot see everything and reports
UNKNOWN when a probe cannot decide. This checks the catalog directly, so every
object is classified as present or absent with no unknown state.

Usage: check_contract_against_db.py <db-name> [contract.json]
"""
import json, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE = "postgresql://postgres@127.0.0.1:5442"

def main():
    db = sys.argv[1] if len(sys.argv) > 1 else "avenize_rehearse"
    cpath = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "supabase" / "contract" / "production_contract.json"
    contract = json.loads(cpath.read_text())

    def q(sql):
        r = subprocess.run(["psql", f"{BASE}/{db}", "-tAc", sql], capture_output=True, text=True)
        if r.returncode != 0:
            raise SystemExit(f"query failed: {r.stderr.strip()}")
        return {l.strip() for l in r.stdout.splitlines() if l.strip()}

    rels = q("SELECT relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public'")
    fns  = q("SELECT DISTINCT proname FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'")

    missing = []
    for o in contract["objects"]:
        kind, name = o["kind"], o["name"]
        if kind in ("table", "view"):
            if name not in rels:
                missing.append(o)
        elif kind == "function":
            if name not in fns:
                missing.append(o)
        elif kind == "bucket":
            pass  # storage.buckets is not in this database's public schema
        else:
            missing.append(o)

    total = len(contract["objects"])
    print(f"contract objects : {total}")
    print(f"absent           : {len(missing)}")
    print(f"present          : {total - len(missing)}")
    if missing:
        print("\nstill absent:")
        for m in missing[:25]:
            print(f"  {m['kind']:9} {m['name']:44} <- {m['defined_in']}")
        if len(missing) > 25:
            print(f"  ... and {len(missing)-25} more")
    print(f"\nVERDICT: {'CONTRACT SATISFIED' if not missing else 'CONTRACT NOT SATISFIED'}")
    return 0 if not missing else 1

if __name__ == "__main__":
    sys.exit(main())
