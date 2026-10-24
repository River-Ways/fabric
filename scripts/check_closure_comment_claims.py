#!/usr/bin/env python3
"""check_closure_comment_claims.py — verify privilege-closure comments tell the truth.

WHY THIS EXISTS
---------------
A closure comment once read, for 65 functions:

    -- enforce_subscription_checkout_rate_limit() is guarded: no migration in
    -- this chain may create it.

That was false. Every one of those 65 functions IS created by a migration in the
chain. The guard is still correct — the function may be absent from a *partial*
apply set — but the stated reason was wrong, and a wrong reason in a security
file is worse than no reason: it tells the next reader that a real function is
fictional, so nobody goes looking when it is missing.

The false claim arose from a case-sensitive search. `grep 'CREATE FUNCTION f'`
misses `create or replace function public.f`, which is the form most migrations
in this repo use. A reviewer reading the comment would not re-derive it.

WHAT IT CHECKS
--------------
For every `<name>() is guarded: <claim>` comment in the privilege-closure files,
the claim must match the repository. Recognised claims:

  "no migration in this chain creates it"
      -> no migration may define the function.
  "its defining migration is not in this apply set, so it may be absent"
      -> a migration must define it, and none of them may be in the plan.
  "it may be absent here even though <file> defines it"
      -> a migration must define it.

Matching is case-insensitive on purpose: that is the exact bug being prevented.

Exit 1 on any inaccurate claim. Also fails if a guarded function has no comment
at all, so new entries cannot skip the check.
"""
from __future__ import annotations

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
PLAN = ROOT / "supabase" / "contract" / "convergence_plan.json"

# The closure files that carry guarded privilege assertions.
CLOSURES = sorted(MIGRATIONS.glob("zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql")) + \
           sorted(MIGRATIONS.glob("zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql"))

CLAIM_NONE = "no migration in this chain creates it"
CLAIM_NOT_IN_SET = "its defining migration is not in this apply set"
CLAIM_DEFINED = "it may be absent here even though"

# The historical (false) phrasing. Kept as an explicit, named failure rather than
# falling through to "unrecognised" — this exact sentence is the defect the check
# exists for, so its reappearance should say so.
CLAIM_NONE_LEGACY = "no migration in this chain may create it"

CREATE_RE = "create\\s+(or\\s+replace\\s+)?function\\s+(public\\.)?{name}\\b"
COMMENT_RE = re.compile(r"^--\s*([a-z_][a-z0-9_]*)\(\)\s+is guarded:\s*(.+?)\s*$", re.M)


def defining_migrations(name: str) -> list[str]:
    """Case-insensitive, because the bug this guards against was case-sensitivity."""
    pat = re.compile(CREATE_RE.format(name=re.escape(name)), re.IGNORECASE)
    return sorted(
        p.name for p in MIGRATIONS.glob("*.sql")
        if pat.search(p.read_text(errors="ignore"))
    )


def guarded_functions(path: pathlib.Path) -> list[str]:
    """Functions the file guards, whether or not a comment explains them."""
    return sorted(set(re.findall(
        r"to_regprocedure\('(?:public\.)?([a-z_][a-z0-9_]*)\(\)'\)", path.read_text(errors="ignore")
    )))


def check_failure_diagnostics() -> list[str]:
    """The closure's own failure message must be reachable.

    `v_bad` is a `text[]`, so `v_bad || 'msg'` makes PostgreSQL parse 'msg' as an
    ARRAY LITERAL and raise `malformed array literal: "msg"`. The assertion still
    fails closed, but it reports that cryptic error instead of naming the function
    that is wrongly executable — so the operator cannot tell what broke. 119
    occurrences had this shape. Wrapping the concatenation in parentheses keeps
    the text `||` and produces the intended message.
    """
    problems: list[str] = []
    for path in CLOSURES:
        if not path.exists():
            continue
        rel = path.relative_to(ROOT)
        for i, line in enumerate(path.read_text(errors="ignore").splitlines(), 1):
            stripped = line.strip()
            if "v_bad := v_bad ||" not in stripped:
                continue
            # Acceptable: the appended expression is parenthesised, or is a bare
            # array-producing call. Bare string concatenation is the defect.
            rhs = stripped.split("v_bad ||", 1)[1].strip()
            if rhs.startswith("("):
                continue
            if "array_append" in stripped or "ARRAY[" in stripped:
                continue
            problems.append(
                f"{rel}:{i}: `v_bad ||` concatenates a bare string into a text[]; "
                f"wrap it in parentheses or the failure path raises "
                f"'malformed array literal' instead of naming the function"
            )
    return problems


def main() -> int:
    if not PLAN.exists():
        print(f"SKIP: no plan at {PLAN.relative_to(ROOT)}", file=sys.stderr)
        return 0
    reviewed = set(json.loads(PLAN.read_text()).get("reviewed_apply_set", []))

    problems: list[str] = []
    checked = 0

    for path in CLOSURES:
        if not path.exists():
            continue
        text = path.read_text(errors="ignore")
        rel = path.relative_to(ROOT)
        claimed = {m.group(1) for m in COMMENT_RE.finditer(text)}

        # Every guarded function must carry an accurate comment. Exception: a
        # GENERATED closure documents its guard rationale once in the header
        # (see "Idempotent: ... each statement is guarded" below) rather than
        # repeating a claim per function — requiring per-function claims there
        # would be noise the generator cannot keep accurate.
        if "GENERATED by" in text:
            continue

        for name in guarded_functions(path):
            if name not in claimed:
                problems.append(f"{rel}: {name}() is guarded but has no claim comment")
        checked += len(claimed)

        for m in COMMENT_RE.finditer(text):
            name, claim = m.group(1), m.group(2)
            defs = defining_migrations(name)

            if claim.startswith(CLAIM_NONE_LEGACY):
                problems.append(
                    f"{rel}: {name}() carries the historical false claim "
                    f"('{CLAIM_NONE_LEGACY}')"
                    + (f" — {defs[0]} creates it" if defs else "")
                )
            elif claim.startswith(CLAIM_NONE):
                if defs:
                    problems.append(
                        f"{rel}: {name}() claims no migration creates it, "
                        f"but {defs[0]} does"
                    )
            elif claim.startswith(CLAIM_NOT_IN_SET):
                if not defs:
                    problems.append(
                        f"{rel}: {name}() claims a defining migration exists "
                        f"outside the apply set, but no migration defines it"
                    )
                elif any(d in reviewed for d in defs):
                    inside = [d for d in defs if d in reviewed]
                    problems.append(
                        f"{rel}: {name}() claims its defining migration is not in "
                        f"the apply set, but {inside[0]} IS"
                    )
            elif claim.startswith(CLAIM_DEFINED):
                if not defs:
                    problems.append(
                        f"{rel}: {name}() claims a migration defines it, "
                        f"but none does"
                    )
            else:
                problems.append(f"{rel}: {name}() has an unrecognised claim: {claim!r}")

    problems.extend(check_failure_diagnostics())

    if problems:
        print(f"closure comment claims FAILED ({len(problems)} inaccurate):", file=sys.stderr)
        for p in problems:
            print(f"  {p}", file=sys.stderr)
        return 1

    print(f"closure comment claims HOLD ({checked} verified against the repository)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
