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

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATION = (
    ROOT / "supabase" / "migrations"
    / "zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql"
)

HELPERS = {"is_business_member", "assert_staff_in_business", "assert_business_access"}
BUSINESS_GUARDS = ("is_business_member", "assert_staff_in_business", "assert_business_access")
# An identity-binding guard compares the acting identity to the caller. A bare
# `auth.uid() IS NULL` proves only that a session exists — it does NOT bind the
# target row to the caller, so it must not count as a self-scope guard.
SELF_SCOPE = re.compile(
    r"(?:IS\s+DISTINCT\s+FROM|=|<>)\s*\(?\s*(?:select\s+)?auth\.uid\(\)",
    re.IGNORECASE,
)

FUNC_RE = re.compile(
    r"create\s+or\s+replace\s+function\s+public\.(\w+)\s*\((.*?)\)\s*(.*?)"
    r"AS\s+\$(\w*)\$(.*?)\$\4\$",
    re.IGNORECASE | re.DOTALL,
)


def sanitize(sql: str) -> str:
    """Strip comments and single-quoted string literals so a guard that exists
    only in prose is not counted as a real guard.

    The check is a static token/regex match, so without this it can be satisfied
    by a `--` or `/* */` comment, or by a string literal that merely mentions the
    guard. Dollar-quoted literals are NOT stripped here (the function body itself
    is dollar-quoted) — they are stripped per-body in `body_is_guarded`.
    """
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.DOTALL)  # block comments
    sql = "\n".join(re.sub(r"--.*$", "", line) for line in sql.splitlines())  # line comments
    sql = re.sub(r"'(?:[^']|'')*'", "''", sql)  # single-quoted string literals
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
