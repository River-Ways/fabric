#!/usr/bin/env python3
"""check_final_authorization_state.py — Task 7 guard.

`zzzz..._tenant_rpc_authorization_closure.sql` asserts (block B) that no
SECURITY DEFINER RPC accepting `p_business_id` is callable by `authenticated`
without a membership predicate in its body. It asserts that at ITS OWN point in
the apply order. A migration that runs later and grants EXECUTE moves the
database past the assertion without ever re-checking it — measured on the
pre-merge candidates: `function_privilege_closure` (position 28 of 34, 25 of 32)
grants `enforce_approval(...)` and `run_business_health_audit(uuid)` after the
closure has already finished asserting.

This check evaluates the SAME invariant against the FINAL state: every grant to
`authenticated` anywhere in the reviewed set, resolved against the last
definition of that function in the chain. It fails when a later grant reopens
something the closure assumed was closed.

Model (documented approximation, no database required):
  * effective privilege per signature = the LAST grant/revoke for that
    signature as the reviewed set is applied in order;
  * effective body per function       = the LAST `CREATE OR REPLACE FUNCTION
    public.<name>` in the chain (filename order), i.e. the converged state;
  * "membership predicate" is the closure's own word list, copied verbatim so
    the two checks can never disagree.

Exit 0 clean, 1 offenders, 2 usage error.
"""
from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
APPROVED = Path(os.environ.get("APPROVED_FILE", str(ROOT / "supabase" / "contract" / "convergence_plan.approved.json"))).resolve()

# Copied from the closure's assertion B — keep in sync deliberately, not
# accidentally: a divergence would let one check pass while the other fails.
PREDICATE = re.compile(
    r"assert_business_access|is_business_member|auth\.uid\(\)|get_current_staff"
    r"|has_business_role|export_authority_for_user",
    re.IGNORECASE,
)
# Closure assertion B's own exemptions.
EXEMPT_NAMES = {"get_public_profile", "get_invite_info"}

GRANT = re.compile(
    r"grant\s+execute\s+on\s+function\s+(?:public\.)?([a-z_]\w*)\s*\(([^)]*)\)"
    r".*?\bto\b\s+([^;]+);",
    re.IGNORECASE | re.DOTALL,
)
REVOKE = re.compile(
    r"revoke\s+all\s+on\s+function\s+(?:public\.)?([a-z_]\w*)\s*\(([^)]*)\)"
    r".*?\bfrom\b\s+([^;]+);",
    re.IGNORECASE | re.DOTALL,
)
CREATE_FN = re.compile(
    r"create\s+or\s+replace\s+function\s+(?:public\.)?([a-z_]\w*)\s*\(",
    re.IGNORECASE,
)


def strip_line_comments(sql: str) -> str:
    return re.sub(r"--[^\n]*", "", sql)


def normalize_sig(name: str, args: str) -> str:
    args = re.sub(r"\s+", " ", args.strip()).lower()
    return f"{name}({args})"


def definitions() -> dict[str, str]:
    """Last definition text per function name across the chain (filename order)."""
    out: dict[str, str] = {}
    for path in sorted(MIGRATIONS.glob("*.sql")):
        sql = strip_line_comments(path.read_text(errors="replace"))
        hits = list(CREATE_FN.finditer(sql))
        for i, m in enumerate(hits):
            end = hits[i + 1].start() if i + 1 < len(hits) else len(sql)
            out[m.group(1).lower()] = sql[m.start():end]
    return out


def main() -> int:
    if not APPROVED.exists():
        print("no approved snapshot", file=sys.stderr)
        return 2
    reviewed = json.loads(APPROVED.read_text())["reviewed_apply_set"]

    # effective privilege per signature, resolved in apply order
    state: dict[str, tuple[bool, str]] = {}  # sig -> (authenticated?, origin)
    for fname in reviewed:
        path = MIGRATIONS / fname
        if not path.exists():
            print(f"reviewed set names a migration not in the tree: {fname}", file=sys.stderr)
            return 2
        sql = strip_line_comments(path.read_text(errors="replace"))
        for rx, grant in ((REVOKE, False), (GRANT, True)):
            for m in rx.finditer(sql):
                sig = normalize_sig(m.group(1), m.group(2))
                targets = [t.strip().lower() for t in m.group(3).split(",")]
                if grant:
                    if "authenticated" in targets:
                        state[sig] = (True, fname)
                elif "authenticated" in targets:
                    state[sig] = (False, fname)

    defs = definitions()
    offenders, definer_checked = evaluate(state, defs)
    report(offenders, len(state), definer_checked)
    if offenders:
        return 1

    # Negative control: the check must discriminate, not merely pass. Re-run the
    # identical evaluation with the membership predicate removed from ONE body
    # (run_business_health_audit — the exact function Session 9 reported as
    # reopened). If the check still reports clean, it is asserting nothing.
    tampered = dict(defs)
    rbha = "run_business_health_audit"
    if rbha not in tampered:
        print("self-test skipped: fixture function not in chain", file=sys.stderr)
        return 1
    tampered[rbha] = PREDICATE.sub("_predicate_removed_", tampered[rbha])
    bad, _ = evaluate(state, tampered)
    if not bad:
        print("SELF-TEST FAILED: removing the membership predicate was not detected",
              file=sys.stderr)
        return 1
    print(f"# self-test: predicate removal detected on {bad[0][0]} "
          f"(negative control, {len(bad)} offender)")
    return 0


def evaluate(state: dict[str, tuple[bool, str]], defs: dict[str, str]):
    """-> (offenders, definer_checked). Pure, so the self-test can re-run it."""
    offenders, definer_checked = [], 0
    for sig, (callable_, origin) in sorted(state.items()):
        if not callable_:
            continue
        name = sig.split("(", 1)[0]
        body = defs.get(name)
        if body is None:
            continue  # defined outside the chain — cannot be asserted here
        if name in EXEMPT_NAMES:
            continue
        if "security definer" not in body.lower():
            continue
        definer_checked += 1
        if "p_business_id" not in body.lower():
            continue  # closure invariant is scoped to p_business_id
        if PREDICATE.search(body):
            continue
        offenders.append((sig, origin))
    return offenders, definer_checked


def report(offenders, resolved, definer_checked) -> None:
    print(f"# final-state authorization: {resolved} signatures resolved, "
          f"{definer_checked} SECURITY DEFINER grants inspected")
    if offenders:
        print("# FAIL: a later grant reopens a SECURITY DEFINER RPC that accepts "
              "p_business_id and carries no membership predicate:")
        for sig, origin in offenders:
            print(f"#   {sig}  (granted by {origin})")
    else:
        print("# ok: every authenticated-callable SECURITY DEFINER RPC taking "
              "p_business_id carries a membership predicate in its final body")


if __name__ == "__main__":
    sys.exit(main())