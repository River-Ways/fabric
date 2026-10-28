#!/usr/bin/env python3
"""No-database replay guard for multiply-defined tenant RPCs.

WHY THIS EXISTS
    Issue #636. `public.intelligence_capacity(uuid)` is defined twice in the
    migration chain:

      20260101000006_applied_intelligence.sql   LANGUAGE sql,    no guard
      zz_rpc_role_authorization_closure.sql     LANGUAGE plpgsql, is_business_member guard

    On a clean apply the `zz_...` definition wins. On a REPLAY the `zz_...`
    file aborts early (it re-creates other functions whose return type changed
    since the earlier migration), so it never reaches its own
    `intelligence_capacity` definition; the earlier `LANGUAGE sql`, unguarded
    body is reinstalled by its `CREATE OR REPLACE`, and the row-level grant to
    `authenticated` is re-issued. The tenant closure's post-condition (section D
    of zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql) then raises:

        tenant rpc closure failed: an authenticated-callable SECURITY DEFINER
        RPC still accepts p_business_id without a membership guard

    The lesson is the one `check_rpc_authorization.py` already teaches for a
    different shape: the defect is not "one function lost its guard", it is that
    nothing checked the shape. A function that `CREATE OR REPLACE` appears more
    than once can end up in *any* of its written forms depending on which
    migration aborts first. The only safe state is that every written form is
    guarded.

WHAT IT FLAGS
    A `SECURITY DEFINER` function that:
      * is defined more than once by `CREATE [OR REPLACE] FUNCTION` across
        `supabase/migrations/*.sql`, in apply order, and
      * accepts a `p_business_id` parameter, and
      * has at least one definition whose body carries no membership predicate.

    Also flags the narrower failure directly: the last definition in apply order
    for such a function is unguarded.

    Single-definition functions are intentionally out of scope — that shape is
    `check_rpc_authorization.py`'s job, and duplicating it here would produce
    noise, not signal.

USAGE
    python3 scripts/check_migration_replay_guards.py
    python3 scripts/check_migration_replay_guards.py --json

    Exit 0 when every multiply-defined tenant RPC is guarded in every form.
    Exit 1 when a written form is unguarded. No database, no network.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"

# A body carries authorization if it tests real membership. `auth.uid()` alone
# is an actor lookup and authorizes nothing (see check_rpc_authorization.py).
GUARD_RE = re.compile(
    r"assert_business_access|is_business_member|has_business_role"
    r"|get_current_staff|export_authority_for_user",
    re.IGNORECASE,
)

# `CREATE [OR REPLACE] FUNCTION [schema.]name(args) ... <body>` up to the next
# top-level statement boundary. Deliberately conservative: we only need the
# header, the security flag, the parameter names and the body text.
FUNC_RE = re.compile(
    r"CREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+"
    r"(?P<name>(?:[a-z_][a-z0-9_]*\.)?[a-z_][a-z0-9_]*)\s*"
    r"\((?P<args>[^)]*)\)\s*"
    r"(?P<attrs>.*?)"
    r"AS\s+\$(?P<tag>[a-z_]*)\$(?P<body>.*?)\$(?P=tag)\$",
    re.IGNORECASE | re.DOTALL,
)


def strip_sql_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.DOTALL)
    return re.sub(r"--[^\n]*", " ", text)


def normalise_name(name: str) -> str:
    name = name.lower()
    return name if "." in name else f"public.{name}"


def scan() -> list[dict]:
    defs: list[dict] = []
    for path in sorted(MIGRATIONS.glob("*.sql")):
        raw = path.read_text(encoding="utf-8", errors="replace")
        for m in FUNC_RE.finditer(raw):
            args = m.group("args") or ""
            if "p_business_id" not in args.lower():
                continue
            attrs = m.group("attrs") or ""
            if not re.search(r"SECURITY\s+DEFINER", attrs, re.IGNORECASE):
                continue
            body = m.group("body") or ""
            defs.append(
                {
                    "name": normalise_name(m.group("name")),
                    "file": path.name,
                    "line": raw[: m.start()].count("\n") + 1,
                    "guarded": bool(GUARD_RE.search(body)),
                    "language": (
                        re.search(r"LANGUAGE\s+([a-z]+)", attrs, re.IGNORECASE).group(1).lower()
                        if re.search(r"LANGUAGE\s+([a-z]+)", attrs, re.IGNORECASE)
                        else "sql"
                    ),
                }
            )
    return defs


def evaluate(defs: list[dict]) -> tuple[list[dict], list[dict]]:
    by_name: dict[str, list[dict]] = {}
    for d in defs:
        by_name.setdefault(d["name"], []).append(d)

    findings: list[dict] = []
    checked: list[dict] = []
    for name, group in sorted(by_name.items()):
        if len(group) < 2:
            continue
        # group preserves apply order because scan() sorts by filename.
        checked.append(
            {
                "name": name,
                "definitions": [
                    {"file": d["file"], "line": d["line"], "guarded": d["guarded"]} for d in group
                ],
                "last_definition_guarded": group[-1]["guarded"],
            }
        )
        for d in group:
            if not d["guarded"]:
                findings.append(
                    {
                        "name": name,
                        "file": d["file"],
                        "line": d["line"],
                        "language": d["language"],
                        "reason": "unguarded form of a multiply-defined tenant RPC",
                    }
                )
        if not group[-1]["guarded"]:
            findings.append(
                {
                    "name": name,
                    "file": group[-1]["file"],
                    "line": group[-1]["line"],
                    "language": group[-1]["language"],
                    "reason": "last definition in apply order is unguarded",
                }
            )
    return findings, checked


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--json", action="store_true", help="machine-readable output")
    args = ap.parse_args()

    defs = scan()
    findings, checked = evaluate(defs)

    if args.json:
        print(
            json.dumps(
                {
                    "scanned_definitions": len(defs),
                    "multiply_defined_tenant_rpcs": checked,
                    "findings": findings,
                },
                indent=2,
            )
        )
    else:
        print(
            f"migration replay guard — scanned {len(defs)} SECURITY DEFINER "
            f"p_business_id definition(s), {len(checked)} multiply-defined function(s)"
        )
        for c in checked:
            print(f"  {c['name']}:")
            for d in c["definitions"]:
                mark = "guarded" if d["guarded"] else "UNGUARDED"
                print(f"    [{mark}] {d['file']}:{d['line']}")
        if findings:
            print(f"\nFAIL — {len(findings)} unguarded written form(s):")
            for f in findings:
                print(f"  {f['name']} ({f['language']}) {f['file']}:{f['line']} — {f['reason']}")
        else:
            print("\nOK — every written form of every multiply-defined tenant RPC is guarded")

    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
