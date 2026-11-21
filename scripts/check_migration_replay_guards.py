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
    `authenticated` is re-issued. The tenant closure's post-condition then
    raises:

        tenant rpc closure failed: an authenticated-callable SECURITY DEFINER
        RPC still accepts p_business_id without a membership guard

    The defect is not "one function lost its guard", it is that nothing checked
    the shape. A function that `CREATE OR REPLACE` appears more than once can
    end up in *any* of its written forms depending on which migration aborts
    first. The only safe state is that every written form is guarded.

    Issue #640 tracks the class this one function belongs to.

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

WHAT COUNTS AS A GUARD
    A membership predicate. Three written forms are accepted, because all three
    appear in this chain and all three deny a caller who is not a member:

      * a helper call: `assert_business_access`, `is_business_member`,
        `has_business_role`, `get_current_staff`, `export_authority_for_user`;
      * an inline predicate joining `public.staff` to `auth.uid()` — the form
        used by `current_metrics`, `country_market_analysis`, `is_business_in_trial`,
        `payment_funnel_summary` and `log_platform_error`;
      * an inline predicate over `business_members` / `organization_members` /
        `memberships`.

    `auth.uid()` alone is an actor lookup and authorizes nothing, so a body that
    mentions only `auth.uid()` is still reported. Mentioning a membership
    relation and `auth.uid()` in the same body is not enough either: the row of
    the relation must be selected *for this caller* (`s.user_id = auth.uid()`,
    or a variable bound to `auth.uid()` and then compared). `SELECT count(*)
    FROM public.staff` beside `auth.uid()` authorizes nothing and is reported,
    so the scanner fails closed on a non-correlated body.

A NOTE ON FALSE NEGATIVES
    This is a static scanner, not a database. A body whose membership predicate
    is written in a shape none of the patterns above recognise (a dynamic
    `EXECUTE`, an unusual join) is reported as UNGUARDED and must be confirmed
    by reading the source. A false positive is a review prompt; a false negative
    is the defect this file exists to catch. The scanner fails closed.

BASELINE
    This guard is wired into blocking CI. The chain currently carries known
    unguarded forms (issue #640); fixing them means editing migrations in the
    approved apply set, which is a human scope decision. To block *new*
    regressions without forcing that decision, the check is a ratchet against
    `scripts/migration_replay_guards_baseline.json`, the same pattern
    `check_shadowed_repair_coverage.py` uses:

      * a finding whose (function, file) is NOT in the baseline -> exit 1;
      * a baselined finding that is now guarded -> reported, not a failure.

    `--update-baseline` rewrites the baseline from the current tree. It is a
    reviewed, deliberate act: it should only be used when a finding is genuinely
    accepted, never to silence a new one.

USAGE
    python3 scripts/check_migration_replay_guards.py
    python3 scripts/check_migration_replay_guards.py --json
    python3 scripts/check_migration_replay_guards.py --update-baseline

    Exit 0 when no unbaselined written form is unguarded.
    Exit 1 when a new written form is unguarded. No database, no network.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"
BASELINE = ROOT / "scripts" / "migration_replay_guards_baseline.json"

# A body carries authorization if it tests real membership. `auth.uid()` alone
# is an actor lookup and authorizes nothing (see check_rpc_authorization.py).
HELPER_GUARD_RE = re.compile(
    r"assert_business_access|is_business_member|has_business_role"
    r"|get_current_staff|export_authority_for_user",
    re.IGNORECASE,
)
# Inline membership predicate: a staff/membership relation read by the caller.
INLINE_MEMBERSHIP_RE = re.compile(
    r"(?:public\.)?(?:staff|business_members|organization_members|memberships)\b",
    re.IGNORECASE,
)
ACTOR_RE = re.compile(r"auth\.uid\(\)", re.IGNORECASE)
# The caller must be *correlated* with the membership relation, not merely
# mentioned next to it. `SELECT count(*) FROM public.staff` beside
# `auth.uid()` authorizes nothing; a row of the relation has to be selected
# for this caller. Accept a direct comparison, or a variable bound to the
# actor and then compared.
CORRELATED_ACTOR_RE = re.compile(
    r"(?:user_id|auth_user_id|member_id|created_by|owner_id)\s*=\s*auth\.uid\(\)"
    r"|auth\.uid\(\)\s*=\s*[\w.]*(?:user_id|member_id)",
    re.IGNORECASE,
)
ACTOR_VAR_RE = re.compile(r"(\w+)\s+uuid\s*:=\s*auth\.uid\(\)", re.IGNORECASE)


def strip_sql_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.DOTALL)
    return re.sub(r"--[^\n]*", " ", text)


def body_is_guarded(body: str) -> bool:
    # A predicate mentioned only in a comment authorizes nothing.
    code = strip_sql_comments(body)
    if HELPER_GUARD_RE.search(code):
        return True
    # An inline predicate is a membership relation tested against the caller.
    # Mentioning a membership relation and `auth.uid()` in the same body is not
    # enough: the relation must be correlated with the actor, or the body is
    # unguarded and the scanner must fail closed.
    if not (INLINE_MEMBERSHIP_RE.search(code) and ACTOR_RE.search(code)):
        return False
    if CORRELATED_ACTOR_RE.search(code):
        return True
    for var in ACTOR_VAR_RE.findall(code):
        if re.search(
            rf"(?:user_id|member_id|auth_user_id)\s*=\s*{re.escape(var)}\b",
            code,
            re.IGNORECASE,
        ):
            return True
    return False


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
            language = re.search(r"LANGUAGE\s+([a-z]+)", attrs, re.IGNORECASE)
            defs.append(
                {
                    "name": normalise_name(m.group("name")),
                    "file": path.name,
                    "line": raw[: m.start()].count("\n") + 1,
                    "guarded": body_is_guarded(body),
                    "language": language.group(1).lower() if language else "sql",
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


def finding_key(f: dict) -> str:
    return f"{f['name']}::{f['file']}"


def load_baseline() -> set[str]:
    if not BASELINE.exists():
        return set()
    data = json.loads(BASELINE.read_text(encoding="utf-8"))
    return set(data.get("known_unguarded", []))


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--json", action="store_true", help="machine-readable output")
    ap.add_argument(
        "--update-baseline",
        action="store_true",
        help="rewrite the baseline from the current tree (reviewed act)",
    )
    args = ap.parse_args()

    defs = scan()
    findings, checked = evaluate(defs)

    if args.update_baseline:
        keys = sorted({finding_key(f) for f in findings})
        BASELINE.write_text(
            json.dumps(
                {
                    "_comment": (
                        "Ratchet baseline for check_migration_replay_guards.py. "
                        "Known unguarded forms of multiply-defined tenant RPCs "
                        "(issue #640). New findings fail CI; removing an entry "
                        "requires the form to be guarded."
                    ),
                    "known_unguarded": keys,
                },
                indent=2,
            )
            + "\n",
            encoding="utf-8",
        )
        print(f"baseline updated: {len(keys)} known unguarded form(s)")
        return 0

    baseline = load_baseline()
    new_findings = [f for f in findings if finding_key(f) not in baseline]
    resolved = sorted(baseline - {finding_key(f) for f in findings})

    if args.json:
        print(
            json.dumps(
                {
                    "scanned_definitions": len(defs),
                    "multiply_defined_tenant_rpcs": checked,
                    "findings": findings,
                    "new_findings": new_findings,
                    "resolved_baseline_entries": resolved,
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
        if new_findings:
            print(f"\nFAIL — {len(new_findings)} NEW unguarded written form(s):")
            for f in new_findings:
                print(f"  {f['name']} ({f['language']}) {f['file']}:{f['line']} — {f['reason']}")
            print(
                "\nA new unguarded form of a multiply-defined tenant RPC was added. "
                "Guard it, or (only if the finding is genuinely accepted) re-run with "
                "--update-baseline and explain why in the commit."
            )
        else:
            print(
                f"\nOK — {len(findings)} known unguarded form(s) (all baselined), "
                "no new regressions"
            )
        if resolved:
            print(
                f"\nnote: {len(resolved)} baselined form(s) are now guarded and can be "
                f"dropped from the baseline: {', '.join(resolved)}"
            )

    return 1 if new_findings else 0


if __name__ == "__main__":
    sys.exit(main())
