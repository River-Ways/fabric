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
SELF_SCOPE = re.compile(r"auth\.uid\(\)\s*IS\s+NULL|IS\s+DISTINCT\s+FROM\s+auth\.uid\(\)", re.IGNORECASE)

FUNC_RE = re.compile(
    r"create\s+or\s+replace\s+function\s+public\.(\w+)\s*\((.*?)\)\s*(.*?)"
    r"AS\s+\$(\w*)\$(.*?)\$\4\$",
    re.IGNORECASE | re.DOTALL,
)


def strip_line_comments(sql: str) -> str:
    """Remove `--` line comments so a guard mentioned only in a comment does not
    count as a real guard. (Block comments are not used in this migration, and a
    naive /* */ strip could mangle string literals, so we keep it to `--`.)"""
    return "\n".join(re.sub(r"--.*$", "", line) for line in sql.splitlines())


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
    funcs = functions(strip_line_comments(MIGRATION.read_text(errors="ignore")))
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
        # SECURITY DEFINER appears in the header between the signature and AS.
        has_business = any(tok in body for tok in BUSINESS_GUARDS)
        has_self = bool(SELF_SCOPE.search(body))
        if has_business or has_self:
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
