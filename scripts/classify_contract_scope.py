#!/usr/bin/env python3
"""Classify the gap between the canonical contract and what the bounded apply set restores.

CL-53 asks a precise question: the reviewed apply set repairs measured *drift*
(18 missing objects + column drift + signature drift), but the canonical
contract declares ~1217 objects. Which contract objects are actually restored
by the set, which remain absent afterwards, and does anything depend on them?

Inputs (both committed or regenerable):
  --catalog   output of probe_full_contract_catalog.py  (live measurement)
  --plan      supabase/contract/convergence_plan.json   (the reviewed set)

Output: a machine-readable classification with one row per absent object:
  restored_by_set   the reviewed set CREATES it  -> absent now, present after
  still_absent      the reviewed set does not create it -> absent after too
  ...and for each still_absent object, whether the app, the edge functions, or
  a function body references it. An UNGUARDED function-body reference is a live
  defect: the function is callable but raises `relation does not exist`.

Dependency detection is deliberately conservative:
  - app/edge reference   -> regex over src/ and supabase/functions/
  - function dependency  -> the object name appears in a CREATE FUNCTION body
                            from a migration, and that statement does not guard
                            with to_regclass()
A guarded reference (`to_regclass(...) IS NULL THEN RETURN`) is NOT a
dependency: the function tolerates the object's absence by construction.

Read-only. No database access.

Usage:
  python3 scripts/classify_contract_scope.py \
      --catalog /tmp/full_catalog.json \
      --out docs/operations/CL53_CONTRACT_SCOPE_CLASSIFICATION.json
"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import sys
from collections import defaultdict

ROOT = pathlib.Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"
PLAN = ROOT / "supabase" / "contract" / "convergence_plan.json"

CREATE_OBJ = (
    r'CREATE\s+(?:OR\s+REPLACE\s+)?(?:TABLE|VIEW|MATERIALIZED\s+VIEW)\s+'
    r'(?:IF\s+NOT\s+EXISTS\s+)?(?:public\.)?"?{name}"?\b'
)
CREATE_FN = r"CREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+(?:public\.)?([a-z0-9_]+)\s*\("


def strip_sql_comments(sql: str) -> str:
    """Remove `--` line comments and `/* */` block comments.

    Without this, a dependency is reported whenever an object is merely NAMED in
    prose -- "Rebuild from reporting structure" reads as a dependency on
    `reporting_structure`. Every false positive in the first version of this
    check was a comment.
    """
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    return re.sub(r"--[^\n]*", " ", sql)


def function_bodies(sql: str):
    """Yield (name, body) for each CREATE FUNCTION, body bounded correctly.

    A naive "from the opening paren to the next CREATE FUNCTION" slice over-reads:
    it swallows every DDL statement that follows the function, so a table created
    in a later policy statement looks like a table the function reads. Bound the
    body at its own closing dollar-quote instead.
    """
    for m in re.finditer(CREATE_FN, sql, re.I):
        name = m.group(1)
        # Find the dollar-quote tag that opens the body.
        tail = sql[m.end():]
        q = re.search(r"\$[A-Za-z_0-9]*\$", tail)
        if not q:
            continue
        tag = q.group(0)
        start = q.end()
        end = tail.find(tag, start)
        if end < 0:
            continue
        yield name, strip_sql_comments(tail[start:end])

APP_ROOTS = ("src/", "supabase/functions/")

# Functions confirmed present in production by a live probe. Kept as a small
# explicit list rather than re-probed here so the classifier stays offline and
# reproducible; refresh it with scripts/probe_live_functions.sh and record the
# date. A dependency only bites when its function is in this set.
LIVE_FUNCTIONS: set[str] = set(
    (ROOT / "supabase" / "contract" / "live_functions.txt").read_text().split()
) if (ROOT / "supabase" / "contract" / "live_functions.txt").exists() else set()


def read(p: pathlib.Path) -> str:
    try:
        return p.read_text(errors="replace")
    except Exception:  # noqa: BLE001
        return ""


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--catalog", default="/tmp/full_catalog.json")
    ap.add_argument("--plan", default=str(PLAN))
    ap.add_argument("--out", default="/tmp/cl53_classification.json")
    args = ap.parse_args()

    cat = json.loads(pathlib.Path(args.catalog).read_text())
    plan = json.loads(pathlib.Path(args.plan).read_text())
    reviewed = plan["reviewed_apply_set"]

    absent = sorted(cat["absent_referenced"] + cat["absent_unreferenced"])

    # What does the reviewed set CREATE?
    restored: set[str] = set()
    for mig in reviewed:
        p = MIGRATIONS / mig
        if not p.exists():
            continue
        c = read(p)
        for n in absent:
            if re.search(CREATE_OBJ.format(name=re.escape(n)), c, re.I):
                restored.add(n)

    still_absent = [n for n in absent if n not in restored]

    # App / edge references.
    app_refs: dict[str, list[str]] = defaultdict(list)
    for root in APP_ROOTS:
        for p in (ROOT / root).rglob("*"):
            if p.is_file() and p.suffix in (".ts", ".tsx", ".js", ".mjs"):
                c = read(p)
                for n in still_absent:
                    if re.search(rf"\b{re.escape(n)}\b", c):
                        app_refs[n].append(str(p.relative_to(ROOT)))

    # Function-body dependencies (unguarded only).
    #
    # A function is only a LIVE defect if the body that survives to the end of
    # the chain still reads an absent object. A later `CREATE OR REPLACE` can
    # remove the dependency entirely (cost_governor was redefined as a stub that
    # no longer touches its cost tables), so resolve the WINNING definition
    # rather than the first one seen.
    fn_defs: dict[str, list[tuple[str, str]]] = defaultdict(list)  # fn -> [(migration, body)]
    for p in sorted(MIGRATIONS.glob("*.sql")):
        for fn, body in function_bodies(read(p)):
            fn_defs[fn].append((p.name, body))

    fn_deps: dict[str, list[dict]] = defaultdict(list)
    for n in still_absent:
        for fn, defs in fn_defs.items():
            winner_mig, winner_body = defs[-1]  # migrations are sorted; last wins
            if not re.search(rf"\b{re.escape(n)}\b", winner_body):
                continue
            # Tolerated when the reference is guarded by to_regclass, or when the
            # function catches its own errors -- an EXCEPTION handler means the
            # caller gets a result rather than a `relation does not exist` raise.
            stmts = [s for s in winner_body.split(";") if n in s]
            guarded = any("to_regclass" in s for s in stmts)
            tolerant = bool(re.search(r"EXCEPTION\s+WHEN", winner_body, re.I))
            if not (guarded or tolerant):
                fn_deps[n].append({"function": fn, "migration": winner_mig})

    rows = []
    for n in absent:
        r = cat["results"][n]
        if n in restored:
            rows.append({
                "object": n, "kind": r["kind"], "defined_in": r["defined_in"],
                "frontend_referenced": bool(r.get("frontend_referenced")),
                "classification": "restored_by_set",
            })
        else:
            deps = fn_deps.get(n, [])
            # A dependency only bites if the depending function is itself live.
            # An absent function cannot raise: calling it fails at the RPC layer
            # first. So distinguish "would break" from "would break IF present".
            live_deps = [d for d in deps if d["function"] in LIVE_FUNCTIONS]
            rows.append({
                "object": n, "kind": r["kind"], "defined_in": r["defined_in"],
                "frontend_referenced": bool(r.get("frontend_referenced")),
                "classification": "still_absent",
                "app_referenced_by": app_refs.get(n, []),
                "unguarded_function_dependencies": deps,
                "live_function_dependencies": live_deps,
                "impact": (
                    "LIVE_DEFECT" if live_deps or app_refs.get(n)
                    else ("DORMANT" if deps else "NO_CURRENT_CONSUMER")
                ),
            })

    live_defects = [r for r in rows if r.get("impact") == "LIVE_DEFECT"]
    report = {
        "scope": "canonical contract tables+views vs the reviewed apply set",
        "plan": pathlib.Path(args.plan).name,
        "reviewed_apply_set_size": len(reviewed),
        "absent_now": len(absent),
        "restored_by_set": len(restored),
        "still_absent": len(still_absent),
        "still_absent_with_live_impact": len(live_defects),
        "summary": {
            "the_set_restores": sorted(restored),
            "the_set_does_not_restore": still_absent,
            "live_defects": [
                {
                    "object": r["object"],
                    "functions": [d["function"] for d in r["unguarded_function_dependencies"]],
                    "app": r["app_referenced_by"],
                }
                for r in live_defects
            ],
        },
        "rows": rows,
    }
    pathlib.Path(args.out).write_text(json.dumps(report, indent=2, sort_keys=True))

    print(f"absent now                 : {report['absent_now']}")
    print(f"  restored by the reviewed set : {report['restored_by_set']}")
    print(f"  STILL absent afterwards      : {report['still_absent']}")
    print(f"  of those, live impact        : {report['still_absent_with_live_impact']}")
    for d in report["summary"]["live_defects"]:
        print(f"    {d['object']:28} functions={d['functions']} app={len(d['app'])}")
    print(f"\nwrote {args.out}")
    # Nonzero when the set leaves a live defect unresolved — that is the CL-53 signal.
    return 1 if live_defects else 0


if __name__ == "__main__":
    raise SystemExit(main())
