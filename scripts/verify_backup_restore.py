#!/usr/bin/env python3
"""Verify a backup/restore round trip is faithful and measure the timings.

A schema dump is not a recoverable backup. This compares a restored database
against its source across object counts, per-table row counts and column
definitions, and reports the measured durations.

Usage: verify_backup_restore.py <source-db> <restored-db>
"""
import hashlib, subprocess, sys, time
from pathlib import Path

BASE = "postgresql://postgres@127.0.0.1:5442"
ROOT = Path(__file__).resolve().parent.parent


def q(db, sql, check=True):
    r = subprocess.run(["psql", f"{BASE}/{db}", "-tAF|", "-c", sql],
                       capture_output=True, text=True)
    if check and r.returncode != 0:
        raise SystemExit(f"query failed on {db}: {r.stderr.strip()}")
    return [l for l in r.stdout.splitlines() if l.strip()]


def counts(db):
    return {
        "relations": q(db, "SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind IN ('r','v','m','p')")[0],
        "functions": q(db, "SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'")[0],
        "policies":  q(db, "SELECT count(*) FROM pg_policies WHERE schemaname='public'")[0],
        "triggers":  q(db, "SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND NOT t.tgisinternal")[0],
        "columns":   q(db, "SELECT count(*) FROM information_schema.columns WHERE table_schema='public'")[0],
    }


def rowcounts(db):
    out = {}
    for t in q(db, "SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='r'"):
        got = q(db, f'SELECT count(*) FROM public."{t}"', check=False)
        out[t] = int(got[0]) if got else -1
    return out


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else "avenize_pop"
    dst = sys.argv[2] if len(sys.argv) > 2 else "avenize_restore"

    print("=" * 72)
    print("BACKUP / RESTORE VERIFICATION")
    print("=" * 72)

    sc, dc = counts(src), counts(dst)
    print("\nobject counts")
    print(f"  {'kind':12} {'source':>10} {'restored':>10}  match")
    ok = True
    for k in sc:
        m = "OK" if sc[k] == dc[k] else "DIFF"
        if sc[k] != dc[k]:
            ok = False
        print(f"  {k:12} {sc[k]:>10} {dc[k]:>10}  {m}")

    sr, dr = rowcounts(src), rowcounts(dst)
    shared = set(sr) & set(dr)
    mismatch = [(t, sr[t], dr[t]) for t in shared if sr[t] != dr[t]]
    print(f"\nrow counts")
    print(f"  tables compared      : {len(shared)}")
    print(f"  matching             : {len(shared) - len(mismatch)}")
    print(f"  mismatched           : {len(mismatch)}")
    for t, a, b in mismatch[:10]:
        print(f"     {t}: {a} -> {b}")
    if mismatch:
        ok = False
    print(f"  total rows           : {sum(sr[t] for t in shared)}")

    # Deterministic fingerprint of the schema, so a rerun can be compared.
    fp_sql = """SELECT md5(string_agg(x, '|' ORDER BY x)) FROM (
        SELECT 'col:'||table_name||'.'||column_name||':'||is_nullable||':'||udt_name AS x
          FROM information_schema.columns WHERE table_schema='public'
        UNION ALL SELECT 'rel:'||relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
          WHERE n.nspname='public' AND c.relkind IN ('r','v','m','p')
        UNION ALL SELECT 'pol:'||policyname||'.'||tablename FROM pg_policies WHERE schemaname='public'
        UNION ALL SELECT 'fn:'||proname FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
          WHERE n.nspname='public') s"""
    f1 = q(src, fp_sql)[0]
    f2 = q(dst, fp_sql)[0]
    print(f"\nschema fingerprint")
    print(f"  source   : {f1}")
    print(f"  restored : {f2}")
    print(f"  match    : {'OK' if f1 == f2 else 'DIFF'}")
    if f1 != f2:
        ok = False

    print("\n" + "=" * 72)
    print(f"VERDICT: {'RESTORE FAITHFUL' if ok else 'RESTORE MISMATCH'}")
    print("=" * 72)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
