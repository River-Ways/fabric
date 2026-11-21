#!/usr/bin/env python3
"""verify_redteam_closure.py — prove every SECURITY DEFINER function re-declared
by the C2 red-team closure carries a real authorization guard in its body.

Why this exists
---------------
`zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql` closes
cross-tenant BOLA/IDOR on a set of SECURITY DEFINER RPCs. SECURITY DEFINER
bypasses RLS, so the authorization boundary must be INSIDE each function body.
A function re-declared without a guard would silently re-open the very hole the
migration exists to close — and nothing else notices, because the function
still exists with an unchanged signature.

Guard contract (a function is safe when its body proves one of):
  * business-membership guard — calls is_business_member /
    assert_staff_in_business / assert_business_access; or
  * self-scope guard — binds the acting identity to the caller, i.e. an
    `auth.uid()` check such as `p_user_id IS DISTINCT FROM auth.uid()`.
The guard primitives themselves (is_business_member, assert_staff_in_business,
assert_business_access) are exempt: they ARE the boundary.

Exit: 0 when every RPC is guarded; 1 otherwise.
"""
from __future__ import annotations

import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATION = Path(
    os.environ.get("REDTEAM_CLOSURE_FILE")
    or (
        ROOT / "supabase" / "migrations"
        / "zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql"
    )
)

HELPERS = {"is_business_member", "assert_staff_in_business", "assert_business_access"}
BUSINESS_GUARDS = ("is_business_member", "assert_staff_in_business", "assert_business_access")
# An identity-binding guard compares the acting identity to the caller. It must
# bind a PARAMETER to the caller: `p_user_id IS DISTINCT FROM auth.uid()`. A bare
# `auth.uid() IS NULL` proves only that a session exists, and a decoy like
# `auth.uid() = auth.uid()` or `v_x := auth.uid()` binds nothing — neither may
# count as a self-scope guard.
SELF_SCOPE = re.compile(
    r"\bp_\w+\s*(?:IS\s+DISTINCT\s+FROM|IS\s+NOT\s+DISTINCT\s+FROM|<>|!=|=)\s*"
    r"\(?\s*(?:select\s+)?auth\.uid\(\)",
    re.IGNORECASE,
)

FUNC_RE = re.compile(
    r"create\s+or\s+replace\s+function\s+public\.(\w+)\s*\((.*?)\)\s*(.*?)"
    r"AS\s+\$(\w*)\$(.*?)\$\4\$",
    re.IGNORECASE | re.DOTALL,
)


# Every re-declared RPC that must be present with a guard. A closure that omits
# one leaves the live insecure definition in place, so the verifier asserts the
# complete set — not just that whatever is present is guarded.
EXPECTED_RPCS = (
    "get_account_balance",
    "get_direct_reports",
    "get_full_team",
    "objective_progress",
    "acknowledge_recommendation",
    "set_recommendation_decision",
    "mark_recommendation_acted",
    "record_recommendation_outcome",
    "update_leave_balance",
    "deny_time_off",
    "submit_timesheet",
    "recompute_timesheet_totals",
    "increment_saved_search_use",
    "mark_notification_read",
    "award_xp",
    "unlock_achievement",
    "update_streak",
    "increment_user_learning",
)


def strip_block_comments(sql: str) -> str:
    """Remove block comments with depth awareness.

    Postgres NESTS block comments (`/* /* */ */` is one comment). A non-greedy
    `/*.*?*/` terminates at the first `*/`, leaving the tail of a nested comment
    visible to the matcher — a real guard could hide inside what Postgres treats
    as a comment.
    """
    out = []
    depth = 0
    i = 0
    while i < len(sql):
        if sql.startswith("/*", i):
            depth += 1
            i += 2
            continue
        if depth and sql.startswith("*/", i):
            depth -= 1
            i += 2
            continue
        if depth == 0:
            out.append(sql[i])
        i += 1
    return "".join(out)


def sanitize(sql: str) -> str:
    """Strip comments and string literals so a guard that exists only in prose is
    not counted as a real guard.

    Handles: nested block comments, `--` line comments, standard `'...'` strings
    (with `''` escapes) and `E'...'` escape strings. Dollar-quoted literals are
    NOT stripped here (the function body itself is dollar-quoted) — they are
    stripped per-body in `body_is_guarded`.
    """
    sql = strip_block_comments(sql)
    sql = "\n".join(re.sub(r"--.*$", "", line) for line in sql.splitlines())
    sql = re.sub(r"\b[Ee]'(?:[^'\\]|\\.|'')*'", "''", sql)  # E'...' escape strings
    sql = re.sub(r"'(?:[^']|'')*'", "''", sql)  # standard single-quoted strings
    return sql


def strip_dollar_literals(body: str) -> str:
    """Blank dollar-quoted literals inside a function body.

    A body may contain `$tag$ ... $tag$` string literals (any tag other than the
    function's own delimiter). Left in place they can satisfy the token match, so
    they are blanked before matching.
    """
    return re.sub(r"\$\w*\$(?:.*?)\$\w*\$", "''", body, flags=re.DOTALL)


# A guard must be an actual call to the guard helper, not an identifier that
# merely contains its name (`v_assert_business_access_flag`). Require a word
# boundary and an opening paren.
BUSINESS_GUARD_RE = re.compile(
    r"\b(?:" + "|".join(BUSINESS_GUARDS) + r")\s*\(", re.IGNORECASE
)


def body_is_guarded(body: str) -> bool:
    code = strip_dollar_literals(body)
    return bool(BUSINESS_GUARD_RE.search(code) or SELF_SCOPE.search(code))


def functions(text: str) -> list[tuple[str, str, str]]:
    """Return (name, header, body) per function.

    The body is bounded by the function's OWN dollar-quoted terminator
    (`AS $tag$ ... $tag$`), not by a lookahead for the next statement. A
    lookahead-based capture ran the LAST function's body to EOF, swallowing the
    trailing `DO $guard$ ...` block whose list literal contains guard tokens —
    so the last function's guard could be deleted and the check still passed.
    """
    return [
        (m.group(1).lower(), m.group(3), m.group(5))
        for m in FUNC_RE.finditer(text)
    ]


def main() -> int:
    if not MIGRATION.exists():
        print(f"FAIL: closure migration not found: {MIGRATION}", file=sys.stderr)
        return 1
    funcs = functions(sanitize(MIGRATION.read_text(errors="ignore")))
    if not funcs:
        print("FAIL: no functions parsed from the closure migration", file=sys.stderr)
        return 1

    problems: list[str] = []
    guarded: list[str] = []
    for name, header, body in funcs:
        if name in HELPERS:
            continue
        if not re.search(r"security\s+definer", header, re.IGNORECASE):
            problems.append(f"{name}: not SECURITY DEFINER")
        if body_is_guarded(body):
            guarded.append(name)
        else:
            problems.append(f"{name}: NO authorization guard in body (re-opens BOLA/IDOR)")

    rpcs = [n for n, _, _ in funcs if n not in HELPERS]
    print(f"closure migration: {len(funcs)} functions ({len(rpcs)} RPCs + "
          f"{len([n for n, _, _ in funcs if n in HELPERS])} helpers)")

    # Completeness: every expected re-declared RPC must be present. Omitting one
    # leaves the live insecure definition in place while the file still applies.
    missing = [n for n in EXPECTED_RPCS if n not in rpcs]
    for n in missing:
        problems.append(f"{n}: missing from the closure migration (live insecure "
                        f"definition would remain)")

    # No function may be redefined a second time (a later CREATE OR REPLACE would
    # override the guarded body).
    from collections import Counter
    for name, count in Counter(rpcs).items():
        if count > 1:
            problems.append(f"{name}: redefined {count} times (a later definition overrides the guard)")

    print(f"guarded RPCs: {len(guarded)}/{len(rpcs)}")
    if problems:
        print("FAIL — unguarded functions:", file=sys.stderr)
        for p in problems:
            print(f"  - {p}", file=sys.stderr)
        return 1
    print("PASS — every re-declared RPC carries an authorization guard")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
