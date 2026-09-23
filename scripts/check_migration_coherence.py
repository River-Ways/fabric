#!/usr/bin/env python3
"""Migration-internal coherence gate.

THE DEFECT CLASS THIS CLOSES
    A migration guards a hardening statement behind an existence check:

        IF to_regprocedure('public.foo(uuid)') IS NULL THEN RETURN; END IF;
        EXECUTE 'REVOKE EXECUTE ON FUNCTION public.foo(uuid) ...';

    That guard is correct on its own — it stops an absent function from aborting
    the chain. The failure mode is that the guarded statement SILENTLY DOES
    NOTHING, forever, because `foo` is never created anywhere in the migration
    chain. The file reports success, the chain applies clean, and the intended
    hardening never lands. Nothing in the repo detected this; the committed
    chain references 9 functions and 3 tables that it never creates.

WHY A RATCHET AND NOT A HARD FAIL
    The 12 objects below are pre-existing. Failing the build on day one would
    block every unrelated change, so — exactly like check_design_constitution —
    historical entries live in a baseline that may only BURN DOWN. A newly
    introduced unbacked reference fails immediately, which is the behaviour that
    prevents the drift from growing.

WHAT IT DOES NOT CLAIM
    It does not claim those objects should exist, nor that the live database is
    wrong. Whether each belongs in the chain is an owner decision recorded in
    AVENIZE_IMPLEMENTATION_AUDIT.md. This gate only asserts that the set is
    known, bounded, and shrinking.

Usage:
    python3 scripts/check_migration_coherence.py
    python3 scripts/check_migration_coherence.py --write-baseline
"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
BASELINE = ROOT / "scripts" / "migration_coherence_baseline.json"

RE_CREATE_FN = re.compile(
    r"create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-z0-9_]+)\s*\(", re.I
)
RE_CREATE_TABLE = re.compile(
    r"create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?([a-z0-9_]+)", re.I
)
# to_regprocedure/to_regclass are the repo's idiom for "guard on existence".
RE_REF_FN = re.compile(r"to_regprocedure\(\s*'public\.([a-z0-9_]+)\(", re.I)
RE_REF_TABLE = re.compile(r"to_regclass\(\s*'public\.([a-z0-9_]+)'", re.I)
# Literal EXECUTE '... FUNCTION public.x(...)' — a REVOKE/GRANT issued via EXECUTE.
RE_EXEC_FN = re.compile(
    r"EXECUTE\s*'(?:REVOKE|GRANT)[^']*?FUNCTION\s+public\.([a-z0-9_]+)\s*\(", re.I
)
RE_GUARD_FN = re.compile(r"to_regprocedure\(\s*'public\.([a-z0-9_]+)\(", re.I)
RE_DO_OPEN = re.compile(r"\bDO\s+(\$[A-Za-z0-9_]*\$)", re.I)


def _do_blocks(text: str) -> list[str]:
    """Split a migration into the bodies of its dollar-quoted DO blocks."""
    blocks: list[str] = []
    for m in RE_DO_OPEN.finditer(text):
        tag = m.group(1)
        start = m.end()
        end = text.find(tag, start)
        blocks.append(text[start : end if end != -1 else len(text)])
    return blocks


def _unguarded_revokes(path: pathlib.Path) -> list[tuple[int, str]]:
    """Return (lineno, function) for REVOKEs with no guard in their DO block.

    Scope is the enclosing DO block, not a fixed line window and not the whole
    file. Both alternatives are wrong:

      * A fixed window misreads the repo's guard idiom, where the guard sits
        above a multi-line RAISE WARNING + RETURN before the EXECUTE.
      * File-wide scope would let one guarded REVOKE license every unguarded
        REVOKE of the same function elsewhere in the file — the exact blind
        spot that hides the defect.

    Guards are matched per function name, so a block that guards function A
    while unguardedly revoking B still reports B.

    An unguarded REVOKE/GRANT naming a never-created function raises
    'function ... does not exist' and aborts the entire migration chain — which
    is strictly worse than the guarded silent-no-op this gate mostly hunts.
    """
    text = path.read_text(encoding="utf-8", errors="replace")
    blocks = _do_blocks(text)
    if not blocks:
        return []

    found: list[tuple[int, str]] = []
    for block in blocks:
        guarded = {g.group(1).lower() for g in RE_GUARD_FN.finditer(block)}
        for m in RE_EXEC_FN.finditer(block):
            fn = m.group(1).lower()
            if fn not in guarded:
                # Recover a line number for a useful report.
                offset = text.find(m.group(0))
                lineno = text.count("\n", 0, offset) + 1 if offset != -1 else 0
                found.append((lineno, fn))
    return found


def scan() -> tuple[list[str], list[str], list[tuple[str, int, str]]]:
    """Return (unbacked_functions, unbacked_tables, unguarded_revokes)."""
    files = sorted(MIGRATIONS.glob("*.sql"))
    if not files:
        print(f"FATAL: no migrations found under {MIGRATIONS}")
        sys.exit(2)
    text = {p: p.read_text(encoding="utf-8", errors="replace") for p in files}
    blob = "\n".join(text.values())

    created_fn = {m.group(1).lower() for m in RE_CREATE_FN.finditer(blob)}
    created_tbl = {m.group(1).lower() for m in RE_CREATE_TABLE.finditer(blob)}

    ref_fn = {m.group(1).lower() for m in RE_REF_FN.finditer(blob)}
    ref_tbl = {m.group(1).lower() for m in RE_REF_TABLE.finditer(blob)}

    unguarded: list[tuple[str, int, str]] = []
    for p in files:
        for lineno, fn in _unguarded_revokes(p):
            if fn not in created_fn:
                unguarded.append((p.name, lineno, fn))

    return sorted(ref_fn - created_fn), sorted(ref_tbl - created_tbl), unguarded


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--write-baseline", action="store_true")
    args = ap.parse_args()

    unbacked_fn, unbacked_tbl, unguarded = scan()

    if args.write_baseline:
        BASELINE.write_text(
            json.dumps(
                {
                    "note": (
                        "Objects referenced by the migration chain but never created "
                        "in it. May only burn down. See scripts/check_migration_coherence.py"
                    ),
                    "unbacked_functions": unbacked_fn,
                    "unbacked_tables": unbacked_tbl,
                },
                indent=2,
            )
            + "\n",
            encoding="utf-8",
        )
        print(f"baseline written: {len(unbacked_fn)} functions, {len(unbacked_tbl)} tables")
        return 0

    prior = {"unbacked_functions": [], "unbacked_tables": []}
    if BASELINE.exists():
        prior = json.loads(BASELINE.read_text(encoding="utf-8"))

    # An unguarded REVOKE on a never-created object is always fatal: it would
    # abort the chain, which is the opposite of the guarded silent-no-op case.
    if unguarded:
        print("FAIL  unguarded REVOKE on a function the chain never creates:")
        for f in unguarded:
            print(f"        {f}")
        print("      These abort the migration chain with 'function does not exist'.")
        print("\nRESULT: MIGRATION COHERENCE BROKEN")
        return 1

    allow_fn = set(prior.get("unbacked_functions", []))
    allow_tbl = set(prior.get("unbacked_tables", []))

    new_fn = sorted(set(unbacked_fn) - allow_fn)
    new_tbl = sorted(set(unbacked_tbl) - allow_tbl)
    fixed_fn = sorted(allow_fn - set(unbacked_fn))
    fixed_tbl = sorted(allow_tbl - set(unbacked_tbl))

    for f in unbacked_fn:
        mark = "BASELINE" if f in allow_fn else "NEW"
        print(f"  {mark:9s} function  {f}")
    for t in unbacked_tbl:
        mark = "BASELINE" if t in allow_tbl else "NEW"
        print(f"  {mark:9s} table     {t}")

    if new_fn or new_tbl:
        print()
        for f in new_fn:
            print(f"FAIL  new unbacked function reference: {f}")
        for t in new_tbl:
            print(f"FAIL  new unbacked table reference: {t}")
        print(
            "\nRESULT: MIGRATION COHERENCE BROKEN\n"
            "        A migration references an object the chain never creates.\n"
            "        Either create the object or guard the reference; do not\n"
            "        widen the baseline to silence this."
        )
        return 1

    if fixed_fn or fixed_tbl:
        print()
        for f in fixed_fn:
            print(f"IMPROVED  no longer unbacked: {f}")
        for t in fixed_tbl:
            print(f"IMPROVED  no longer unbacked: {t}")
        print(
            "\nNOTE: the baseline can shrink. Re-run with --write-baseline to lock\n"
            "      in the improvement (the ratchet only tightens)."
        )

    print(
        f"\nmigration coherence: {len(unbacked_fn)} function / {len(unbacked_tbl)} table "
        f"references unbacked (all baselined), 0 unguarded"
    )
    print("RESULT: MIGRATION COHERENCE HOLDS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
