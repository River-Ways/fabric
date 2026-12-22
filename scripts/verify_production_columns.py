#!/usr/bin/env python3
"""Detect production COLUMN drift for frontend-referenced columns.

verify_production_contract.py proves a table EXISTS, but a table can exist while
a column the frontend selects or filters on does not (the "shadowed shape" class
— `CREATE TABLE IF NOT EXISTS` silently skipped because an earlier migration
created the table with a different shape). PostgREST then returns 42703 and the
page breaks, yet the object-level contract check reports the table as healthy.

This script extracts the columns the frontend actually reads (simple
`.from('t').select('a,b')` lists and `.eq/.neq/.gt/...` filter keys), then probes
each against the live PostgREST endpoint. Only an unambiguous 42703 ("column ...
does not exist") is reported as drift — resource embeddings, aliases, aggregates
and PostgREST modifiers are skipped so there are no false positives.

Exit 0 when no confirmed column drift; 1 when any is found (a release blocker
until the repair migrations are applied to production).
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"

# `.from('table')` then, within a bounded window, `.select('a,b,c')`. The window
# must NOT contain another `.from(` — otherwise a column from the next query in
# the same statement is attributed to this table (the classic bleed that turns
# `staff.email` into a false `payroll_runs.email` drift).
RE_FROM_SELECT = re.compile(
    r"\.from\(\s*['\"]([a-zA-Z_][a-zA-Z0-9_]*)['\"]\s*\)"
    r"((?:(?!\.from\()[\s\S]){0,600}?)"
    r"\.select\(\s*['\"]([^'\"]*)['\"]",
)
# `.from('table')` then a filter/ordering call keyed on a bare column name.
RE_FROM_FILTER = re.compile(
    r"\.from\(\s*['\"]([a-zA-Z_][a-zA-Z0-9_]*)['\"]\s*\)"
    r"((?:(?!\.from\()[\s\S]){0,900}?)"
    r"\.(?:eq|neq|gt|gte|lt|lte|like|ilike|is|in|order)\(\s*['\"]([a-zA-Z_][a-zA-Z0-9_]*)['\"]",
)

IDENT = re.compile(r"^[a-z_][a-z0-9_]*$")


def is_plain_column(token: str) -> bool:
    token = token.strip()
    # Reject embeds (staff(id,name)), aliases (x:col), casts (col::text),
    # PostgREST modifiers (col!inner), aggregates (count), json paths (a->b)
    # and anything with whitespace — those cannot be probed with ?select=<col>.
    if not token or any(ch in token for ch in "():!*,>|< ") or token.startswith('"'):
        return False
    return bool(IDENT.match(token))


def extract_frontend_columns() -> dict[str, set[str]]:
    refs: dict[str, set[str]] = {}
    for path in SRC.rglob("*"):
        if path.suffix not in (".ts", ".tsx"):
            continue
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        for m in RE_FROM_SELECT.finditer(text):
            table, select_list = m.group(1), m.group(3)
            # Remove embedded resource selects — with or without the leading name
            # (`staff:staff_id(name,email)`, `job_postings(id,title)`,
            # `provider!inner(name)`). Their columns belong to the embedded table,
            # not this one, so keeping them produces false drift (a phantom
            # meeting_participants.full_name that is really staff.full_name, or
            # kb_pages.kb_spaces that is a table name, not a column).
            select_list = re.sub(r"[A-Za-z0-9_!:]*\([^()]*\)", "", select_list)
            for token in select_list.split(","):
                if is_plain_column(token):
                    refs.setdefault(table, set()).add(token.strip())
        for m in RE_FROM_FILTER.finditer(text):
            table, column = m.group(1), m.group(3)
            if is_plain_column(column):
                refs.setdefault(table, set()).add(column.strip())
    return refs


def request(url: str, key: str, timeout: int = 20):
    req = urllib.request.Request(url, headers={"apikey": key, "Authorization": f"Bearer {key}"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")
    except Exception:
        return 0, ""


def column_defined_in_chain(table: str, column: str) -> str | None:
    """Return the migration that defines `table.column`, or None.

    Distinguishes production deployment drift (the column IS defined in the
    committed chain but not applied live) from a real schema defect (no migration
    ever creates it — a frontend/contract bug, which is more serious).
    """
    col_re = re.compile(rf"\b{re.escape(column)}\b")
    add_re = re.compile(
        rf"alter\s+table\s+(?:if\s+exists\s+)?(?:public\.)?{re.escape(table)}\s+"
        rf"add\s+column\s+(?:if\s+not\s+exists\s+)?{re.escape(column)}\b",
        re.IGNORECASE,
    )
    create_re = re.compile(
        rf"create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?{re.escape(table)}\s*\(",
        re.IGNORECASE,
    )
    for path in sorted((ROOT / "supabase" / "migrations").glob("*.sql")):
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        if add_re.search(text):
            return path.name
        m = create_re.search(text)
        if m:
            # Only scan the parenthesised column list of that CREATE TABLE.
            depth, i = 0, m.end() - 1
            while i < len(text):
                if text[i] == "(":
                    depth += 1
                elif text[i] == ")":
                    depth -= 1
                    if depth == 0:
                        break
                i += 1
            if col_re.search(text[m.end():i]):
                return path.name
    return None


def probe_column(base: str, key: str, table: str, column: str, *, denied_proves_present: bool = False) -> str:
    """Return 'ok', 'drift' (42703 confirmed absent) or 'unknown'.

    `denied_proves_present` is set only when `calibrate_precedence()` has proven,
    on this endpoint, that a permission denial implies the column resolved. With
    a publishable key almost every probe is denied rather than readable, so
    without that calibration the probe classifies almost nothing.
    """
    code, body = request(f"{base}/rest/v1/{table}?select={column}&limit=0", key)
    if code == 0:
        return "unknown"
    compact = body.replace(" ", "")
    if '"code":"42703"' in compact:
        return "drift"
    if code in (200, 206):
        return "ok"
    # 42501 permission denied. Postgres resolves column references during parse
    # analysis, BEFORE the privilege check on the table, so a denial means the
    # column was found. Only trusted once calibrated on this endpoint; otherwise
    # it stays 'unknown' rather than becoming a false 'ok'.
    if denied_proves_present and ('"code":"42501"' in compact or "permissiondenied" in compact):
        return "ok"
    # 404 table missing, etc. — not a column verdict.
    return "unknown"


def calibrate_precedence(base: str, key: str, tables: list[str]) -> tuple[bool, str]:
    """Prove on THIS endpoint that a denial implies the column exists.

    Two probes on a table known to exist: a column that certainly exists and one
    that certainly does not. Precedence is established only if the absent column
    reports 42703 while the present one reports a permission denial. Anything
    else — including an endpoint that answers both the same way — leaves the
    caller in strict mode rather than risking a false clean.
    """
    absent = "avenize_absent_probe_column_xyz"
    for table in tables:
        code_a, body_a = request(f"{base}/rest/v1/{table}?select={absent}&limit=0", key)
        if code_a == 0:
            continue
        if '"code":"42703"' not in body_a.replace(" ", ""):
            continue  # cannot even establish the absent case here
        code_p, body_p = request(f"{base}/rest/v1/{table}?select=id&limit=0", key)
        if code_p == 0:
            continue
        compact = body_p.replace(" ", "")
        if code_p in (200, 206):
            return True, f"calibrated on {table}: present column readable, absent column 42703"
        if '"code":"42501"' in compact or "permissiondenied" in compact:
            return True, f"calibrated on {table}: present column denied (42501), absent column 42703"
    return False, "could not calibrate 42703-vs-42501 precedence on this endpoint; keeping strict mode"



def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", dest="json_out", default=str(ROOT / "supabase" / "contract" / "column_drift_report.json"))
    ap.add_argument("--limit", type=int, default=600)
    ap.add_argument("--quiet", action="store_true", help="suppress the calibration note")
    ap.add_argument(
        "--assume-denied-proves-present",
        action="store_true",
        help=(
            "Skip the live precedence calibration and treat 42501 as proof the "
            "column resolved. Only for offline/testing use: on an endpoint where "
            "that precedence does NOT hold, this would report absent columns as "
            "present — a false clean."
        ),
    )
    ap.add_argument(
        "--allow-inconclusive",
        action="store_true",
        help=(
            "Write the report even when the probe was inconclusive. Off by default: "
            "this file is a committed input to the convergence planner, and an "
            "inconclusive run (rate-limited, timed out, or a key that PostgREST "
            "refuses) reports 0 drift / all-unknown — a false-clean that would make "
            "the planner emit a smaller, wrong plan."
        ),
    )
    args = ap.parse_args()

    base = (os.environ.get("SUPABASE_URL") or os.environ.get("VITE_SUPABASE_URL") or "").rstrip("/")
    key = (
        os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
        or os.environ.get("SUPABASE_KEY")
        or os.environ.get("SUPABASE_ANON_KEY")
        or os.environ.get("VITE_SUPABASE_ANON_KEY")
        or ""
    )
    if not base or not key:
        print("ERROR: set SUPABASE_URL and SUPABASE_KEY (or SUPABASE_SERVICE_ROLE_KEY)", file=sys.stderr)
        return 2

    refs = extract_frontend_columns()
    probes = [(t, c) for t, cols in sorted(refs.items()) for c in sorted(cols)][: args.limit]

    # Establish whether a denial implies the column resolved. A publishable key
    # is denied on nearly every table, so without this the probe classifies
    # almost nothing and reports the whole run as inconclusive — which is what
    # made this check look like it "needs a service-role key". It does not:
    # Postgres resolves column references before the privilege check, so 42703
    # (absent) and 42501 (denied) are distinguishable on a publishable key.
    probe_tables = sorted({t for t, _ in probes})
    if args.assume_denied_proves_present:
        denied_proves_present, calib_detail = True, "assumed by --assume-denied-proves-present (calibration skipped)"
    else:
        denied_proves_present, calib_detail = calibrate_precedence(base, key, probe_tables[:8])
    if not args.quiet:
        print(f"# {calib_detail}")

    drift, ok, unknown = [], 0, 0
    for table, column in probes:
        verdict = probe_column(base, key, table, column, denied_proves_present=denied_proves_present)
        if verdict == "drift":
            defined_in = column_defined_in_chain(table, column)
            drift.append(
                {
                    "table": table,
                    "column": column,
                    "defined_in": defined_in,
                    "kind": "DEPLOYMENT_DRIFT" if defined_in else "SCHEMA_DEFECT",
                }
            )
        elif verdict == "ok":
            ok += 1
        else:
            unknown += 1

    report = {
        "target": base,
        "summary": {"probed": len(probes), "ok": ok, "drift": len(drift), "unknown": unknown},
        "column_drift": drift,
    }

    # A probe that reached nothing is not evidence of no drift. Every column
    # reporting `unknown` means the endpoint refused the key (401/403), the run
    # was rate-limited or cut short, or the limit truncated the probe — and the
    # report would read "0 drift", which is a false-clean. This file is a
    # committed input to scripts/plan_migration_convergence.py, so writing it in
    # that state silently shrinks the convergence plan. Refuse unless the caller
    # says the inconclusive result is itself what they want to record.
    out_path = Path(args.json_out)
    # "Reached nothing" is the degenerate case, but it is not the only
    # inconclusive one. A run can classify a handful of columns and leave the
    # rest unknown — measured live 2026-10-23: probed=600, ok=0, drift=16,
    # unknown=584. That is 2.7% classified, yet the old test (ok == 0 and
    # drift == 0) was false because drift was 16, so the report was written and
    # the tracked input to scripts/plan_migration_convergence.py was replaced by
    # a probe that had reached almost nothing.
    #
    # The question is not whether the probe found drift, it is whether it
    # classified enough of what it attempted for the result to mean anything. A
    # probe that could not classify the majority of its targets is inconclusive
    # regardless of what the minority said.
    classified = ok + len(drift)
    inconclusive = classified * 2 <= len(probes)
    if inconclusive and not args.allow_inconclusive:
        print("Avenize production column drift")
        print("───────────────────────────────")
        print(f"columns probed : {len(probes)}")
        print(f"ok             : {ok}")
        print(f"column drift   : {len(drift)}")
        print(f"unknown        : {unknown}")
        print(
            f"\nREFUSING TO WRITE {out_path}: the probe classified only "
            f"{classified} of {len(probes)} columns ({unknown} unknown). A probe "
            "that reached no column, or could not classify the majority of them, "
            "is an inconclusive run rather than a clean one, and this file feeds "
            "the convergence planner — writing it would shrink the plan. Re-run "
            "when the endpoint answers, or pass --allow-inconclusive to record "
            "the inconclusive result deliberately.",
            file=sys.stderr,
        )
        return 2

    out_path.write_text(json.dumps(report, indent=2), encoding="utf-8")

    print("Avenize production column drift")
    print("───────────────────────────────")
    print(f"columns probed : {len(probes)}")
    print(f"ok             : {ok}")
    print(f"column drift   : {len(drift)}")
    print(f"unknown        : {unknown}")
    for d in drift:
        origin = d["defined_in"] or "NO MIGRATION DEFINES IT (schema defect)"
        print(f"  {d['kind']}: {d['table']}.{d['column']} — {origin}")
    print(f"\nevidence: {args.json_out}")
    if drift:
        print("RESULT: COLUMN DRIFT — apply the repair migrations to production.")
        return 1
    print("RESULT: NO COLUMN DRIFT")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
