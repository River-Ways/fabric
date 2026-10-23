#!/usr/bin/env python3
"""Verify a convergence rehearsal: does the converged database match the
intended state, and did any existing data change?

Runs against a database that has already had the plan applied. Reports three
outcomes per drift class, because collapsing them would hide the distinction
that matters:

  CONVERGED   production was missing the object; the plan supplied it
  RESIDUAL    production and intended state both have the object but disagree
              (type, nullability, default). The plan does not alter existing
              columns, so these remain and are listed for review.
  REGRESSED   the object was already correct and the plan changed it -- this
              must be zero.

Usage: verify_populated_convergence.py <converged-db> <baseline-db> <intended-db>
"""
import json, subprocess, sys
from collections import Counter
from pathlib import Path

BASE = "postgresql://postgres@127.0.0.1:5442"
ROOT = Path(__file__).resolve().parent.parent


def q(db, sql):
    r = subprocess.run(["psql", f"{BASE}/{db}", "-tAF|", "-c", sql],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"query failed on {db}: {r.stderr.strip()}")
    return [l for l in r.stdout.splitlines() if l.strip()]


def colmeta(db):
    out = {}
    for r in q(db, """SELECT table_name, column_name, is_nullable, udt_name,
                             COALESCE(column_default,'~')
                        FROM information_schema.columns WHERE table_schema='public'"""):
        p = r.split("|")
        out[(p[0], p[1])] = {"null": p[2], "type": p[3], "default": p[4]}
    return out


def rels(db):
    return set(q(db, """SELECT c.relname FROM pg_class c JOIN pg_namespace n
                          ON n.oid=c.relnamespace WHERE n.nspname='public'"""))


def fns(db):
    return set(q(db, """SELECT DISTINCT proname FROM pg_proc p JOIN pg_namespace n
                          ON n.oid=p.pronamespace WHERE n.nspname='public'"""))


def main():
    conv = sys.argv[1] if len(sys.argv) > 1 else "avenize_pop"
    base_db = sys.argv[2] if len(sys.argv) > 2 else "avenize_base"
    intended = sys.argv[3] if len(sys.argv) > 3 else "avenize_fresh"

    print("=" * 72)
    print("POPULATED CONVERGENCE VERIFICATION")
    print("=" * 72)

    conv_cols, base_cols, want_cols = colmeta(conv), colmeta(base_db), colmeta(intended)
    conv_rels, base_rels, want_rels = rels(conv), rels(base_db), rels(intended)
    conv_fns, base_fns, want_fns = fns(conv), fns(base_db), fns(intended)

    # ---- 1. contract objects ----
    contract = json.loads((ROOT / "supabase" / "contract" / "production_contract.json").read_text())
    missing = []
    for o in contract["objects"]:
        kind, name = o["kind"], o["name"]
        if kind in ("table", "view") and name not in conv_rels:
            missing.append(o)
        elif kind == "function" and name not in conv_fns:
            missing.append(o)
    print(f"\n1. CONTRACT")
    print(f"   objects required      : {len(contract['objects'])}")
    print(f"   satisfied             : {len(contract['objects']) - len(missing)}")
    print(f"   missing               : {len(missing)}")
    for m in missing[:10]:
        print(f"      {m['kind']:9} {m['name']}")

    # ---- 2. columns: converged / residual / regressed ----
    conv_keys = set(conv_cols)
    print(f"\n2. COLUMNS")
    print(f"   in converged database : {len(conv_keys)}")
    converged = [k for k in conv_keys if k not in base_cols]
    print(f"   CONVERGED (added)     : {len(converged)}")

    common = conv_keys & set(want_cols) & set(base_cols)
    residual = []
    for k in common:
        b, w, c = base_cols[k], want_cols[k], conv_cols[k]
        if (b["null"], b["type"], b["default"]) != (w["null"], w["type"], w["default"]):
            if (c["null"], c["type"], c["default"]) == (b["null"], b["type"], b["default"]):
                residual.append((k, b, w))
    print(f"   RESIDUAL (pre-existing drift, plan does not alter columns): {len(residual)}")

    regressed = [k for k in common
                 if conv_cols[k] != want_cols[k] and base_cols[k] == want_cols[k]]
    print(f"   REGRESSED (was correct, plan changed it)                 : {len(regressed)}")
    for k in regressed[:10]:
        print(f"      {k[0]}.{k[1]}: intended={want_cols[k]} got={conv_cols[k]}")

    if residual:
        by = Counter(k[0] for k, _, _ in residual)
        print(f"\n   residual drift by table (top 12 of {len(by)} tables):")
        for t, n in by.most_common(12):
            print(f"      {t:44} {n}")
        risky = [(k, b, w) for k, b, w in residual
                 if b["type"] != w["type"]]
        print(f"\n   residual drift involving a TYPE change: {len(risky)}")
        for k, b, w in risky[:10]:
            print(f"      {k[0]}.{k[1]}: {b['type']} -> {w['type']}")

    # ---- 3. data preservation ----
    print(f"\n3. DATA PRESERVATION")
    rcf = ROOT / ".artifacts" / "convergence-recovery" / "populated_rowcounts.txt"
    lost = []
    if rcf.exists():
        for line in rcf.read_text().splitlines():
            if not line.strip():
                continue
            t, before = line.split("\t")
            got = q(conv, f'SELECT count(*) FROM public."{t}"')
            after = int(got[0]) if got else 0
            if after < int(before):
                lost.append((t, before, after))
    print(f"   tables compared       : {len(rcf.read_text().splitlines()) if rcf.exists() else 0}")
    print(f"   tables with row loss  : {len(lost)}")
    for t, b, a in lost[:10]:
        print(f"      {t}: {b} -> {a}")

    # ---- 4. tenant integrity: no cross-tenant reassignment ----
    print(f"\n4. TENANT INTEGRITY")
    orphans = q(conv, """
        SELECT count(*) FROM public.staff s
         WHERE s.business_id IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM public.businesses b WHERE b.id = s.business_id)""")
    print(f"   staff rows orphaned from their business: {orphans[0] if orphans else 'n/a'}")

    # ---- 5. RLS ----
    print(f"\n5. RLS")
    tot = q(conv, "SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='r'")
    on = q(conv, "SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='r' AND c.relrowsecurity")
    print(f"   tables                : {tot[0]}")
    print(f"   with RLS enabled      : {on[0]}")

    # ---- verdict ----
    print("\n" + "=" * 72)
    ok = not missing and not regressed and not lost
    print(f"VERDICT: {'CONVERGED' if ok else 'NOT CONVERGED'}")
    if not ok:
        if missing:  print(f"  - {len(missing)} contract objects still absent")
        if regressed: print(f"  - {len(regressed)} columns regressed")
        if lost:     print(f"  - {len(lost)} tables lost rows")
    if residual:
        print(f"  NOTE: {len(residual)} columns carry pre-existing drift the plan does")
        print("        not address; each needs a reviewed ALTER before production.")
    print("=" * 72)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
