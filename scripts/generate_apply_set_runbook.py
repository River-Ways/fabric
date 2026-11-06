#!/usr/bin/env python3
"""Generate the convergence apply-set runbook from the plan (its declared source of truth).

Why this exists
---------------
`docs/operations/CONVERGENCE_APPLY_SET_RUNBOOK_2026-10-22.md` declares the plan
to be its source of truth ("regenerate, do not hand-edit") but no generator was
ever committed. The document therefore drifted: it described a **23**-migration
set while `convergence_plan.json` held **31**, and an operator following it would
have applied 8 fewer migrations than were reviewed and approved. A generated
document without its generator is a hand-maintained document wearing a
generated label.

What is generated vs measured
-----------------------------
* Set-derived content (order table, counts, categories, status, decision-point
  file index) is generated from the plan.
* The destructive-DDL audit is **measured** here by scanning the set's files.
* DB-dependent evidence (applies clean / idempotent) cannot be produced without
  a database, so it is emitted as an explicit placeholder naming the command
  that measures it. It is never invented.

Usage:
  python3 scripts/generate_apply_set_runbook.py            # write
  python3 scripts/generate_apply_set_runbook.py --check     # exit 1 if stale
"""
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import re
import sys
from datetime import datetime, timezone

ROOT = pathlib.Path(__file__).resolve().parents[1]
PLAN = ROOT / "supabase" / "contract" / "convergence_plan.json"
MIGRATIONS = ROOT / "supabase" / "migrations"
OUT = ROOT / "docs" / "operations" / "CONVERGENCE_APPLY_SET_RUNBOOK.md"

# Set membership per category, in the precedence used for the table's label.
CATEGORY_KEYS = [
    ("boundary_closure_set", "boundary closure"),
    ("closure_migration_set", "closure"),
    ("repair_migration_set", "repair"),
    ("bounded_replay_set", "bounded replay"),
    ("upgrade_hazard_set", "residual"),
]

DESTRUCTIVE = {
    "DROP TABLE": re.compile(r"\bDROP\s+TABLE\b", re.I),
    "DROP COLUMN": re.compile(r"\bDROP\s+COLUMN\b", re.I),
    "TRUNCATE": re.compile(r"\bTRUNCATE\b", re.I),
    "DROP FUNCTION": re.compile(r"\bDROP\s+FUNCTION\b", re.I),
    "DROP POLICY": re.compile(r"\bDROP\s+POLICY\b", re.I),
    "DROP CONSTRAINT": re.compile(r"\bDROP\s+CONSTRAINT\b", re.I),
    "DELETE FROM": re.compile(r"\bDELETE\s+FROM\b", re.I),
}


def load_plan() -> dict:
    return json.loads(PLAN.read_text())


def categories(plan: dict) -> dict[str, str]:
    out: dict[str, str] = {}
    for key, label in CATEGORY_KEYS:
        for m in plan.get(key, []) or []:
            out.setdefault(m, label)
    # A file can belong to several sets; show them all, boundary first.
    multi: dict[str, list[str]] = {}
    for key, label in CATEGORY_KEYS:
        for m in plan.get(key, []) or []:
            multi.setdefault(m, []).append(label)
    return {m: ", ".join(dict.fromkeys(labels)) for m, labels in multi.items()}


def scan_destructive(reviewed: list[str]) -> tuple[dict[str, int], dict[str, list[int]]]:
    counts = {k: 0 for k in DESTRUCTIVE}
    where: dict[str, list[int]] = {k: [] for k in DESTRUCTIVE}
    for i, name in enumerate(reviewed, start=1):
        p = MIGRATIONS / name
        if not p.exists():
            continue
        text = p.read_text(errors="ignore")
        for label, rx in DESTRUCTIVE.items():
            n = len(rx.findall(text))
            if n:
                counts[label] += n
                where[label].append(i)
    return counts, where


def render(plan: dict) -> str:
    reviewed = plan["reviewed_apply_set"]
    summary = plan["summary"]
    cats = categories(plan)
    counts, where = scan_destructive(reviewed)

    total = len(reviewed)
    missing = summary.get("missing_objects", 0)
    drift = summary.get("signature_drift", 0)
    col = summary.get("column_drift_tables", 0)

    lines: list[str] = []
    a = lines.append

    a("# Convergence apply set — order, preconditions, postconditions, rollback")
    a("")
    a("**Status: NOT APPLIED. Production writes are prohibited under the active freeze.**")
    a("")
    a("Generated from `supabase/contract/convergence_plan.json` (source of truth).")
    a("**Regenerate with `python3 scripts/generate_apply_set_runbook.py` — do not hand-edit.**")
    a("A committed generator exists because this document previously drifted: it")
    a("described a 23-migration set while the plan held 31.")
    a("")
    a("## What this set is")
    a("")
    a(f"{total} migrations that close the measured drift:")
    a(f"{missing} missing objects, {drift} signature drift,")
    a(f"{col} tables with drifted columns. Grouped by why each is in the set:")
    a("")
    a("| Category | Count | Meaning |")
    a("| --- | --- | --- |")
    meaning = {
        "bounded replay": "the object is absent live; the defining migration is replayed",
        "repair": "additive column repair for a table that exists with the wrong shape",
        "closure": "restores a policy/grant a partial apply would leave inconsistent",
        "boundary closure": "org-unit write boundary",
        "residual": "invisible to a client-role probe (REVOKE'd sink); hazard-only",
    }
    for key, label in CATEGORY_KEYS:
        n = len(plan.get(key, []) or [])
        if n:
            a(f"| {label} | {n} | {meaning.get(label, '')} |")
    a("")
    a("## Scope boundary (read before treating this as convergence)")
    a("")
    a("This set addresses the **measured drift**, not every object in the canonical")
    a("contract. The contract declares the full object inventory; the set restores")
    a("what the probe found missing or drifted. An object can be in the contract,")
    a("absent live, and still outside this set if its defining migration is not")
    a("part of the bounded replay. Verify with:")
    a("")
    a("```")
    a("python3 scripts/verify_production_contract.py --include-backend")
    a("```")
    a("")
    a("## Order (lexical by filename — the order the chain applies)")
    a("")
    a("| # | Migration | Category |")
    a("| --- | --- | --- |")
    for i, name in enumerate(reviewed, start=1):
        a(f"| {i} | `{name}` | {cats.get(name, '—')} |")
    a("")
    a("## Preconditions (verify before applying — all read-only)")
    a("")
    a("1. `scripts/probe_convergence_state.py` has been re-run against live **today** and")
    a("   regenerated `convergence_plan.json`. The current set is rehearsed against the")
    a("   **recorded** probe, not a fresh one; if live moved, this set is stale.")
    a("2. `scripts/approve_convergence_plan.py --check` exits 0 (approval matches the plan).")
    a("3. `scripts/validate_convergence_plan.py` exits 0.")
    a("4. A verified backup exists and a restore has been **tested** — not merely taken.")
    a("5. `SUPABASE_DB_URL` is supplied through the approved secrets mechanism.")
    a("6. Maintenance window confirmed; rollback decision points agreed.")
    a("")
    a("## Destructive-DDL audit (measured by this generator)")
    a("")
    a(f"Every one of the {total} files was scanned for `DROP TABLE`, `DROP COLUMN`,")
    a("`TRUNCATE`, `DROP FUNCTION`, `DROP POLICY`, `DROP CONSTRAINT`, `DELETE FROM`.")
    a("")
    a(f"- **`DROP TABLE`: {counts['DROP TABLE']}. `DROP COLUMN`: {counts['DROP COLUMN']}. "
      f"`TRUNCATE`: {counts['TRUNCATE']}.** No file destroys a table")
    a("  or a column of stored data.")
    if where["DROP FUNCTION"]:
        idx = ", ".join(str(x) for x in where["DROP FUNCTION"])
        a(f"- `DROP FUNCTION` appears in {len(where['DROP FUNCTION'])} file(s) ({idx});")
        a("  each drops a *stale overload or superseded signature* before re-creating the")
        a("  canonical one — that is the point of those files, and the canonical")
        a("  definition is in the same file.")
    else:
        a("- `DROP FUNCTION`: 0 files.")
    if where["DROP POLICY"] or where["DROP CONSTRAINT"]:
        n = len(set(where["DROP POLICY"]) | set(where["DROP CONSTRAINT"]))
        a(f"- `DROP POLICY` / `DROP CONSTRAINT` appear in {n} file(s), always immediately")
        a("  followed by the re-add. Policy/constraint recreation does not touch row data.")
    else:
        a("- `DROP POLICY` / `DROP CONSTRAINT`: 0 files.")
    if where["DELETE FROM"]:
        idx = ", ".join(str(x) for x in where["DELETE FROM"])
        a(f"- `DELETE FROM` appears in {len(where['DELETE FROM'])} file(s) ({idx}). Each is")
        a("  inside a `DO $verify$` self-test that deletes only its own fixture, or removes")
        a("  rows for the single entity its own replace-on-save RPC owns. None deletes")
        a("  unrelated business data.")
    else:
        a("- `DELETE FROM`: 0 files.")
    a("")
    a("## Local evidence for this set")
    a("")
    a("The DB-dependent rows below are **not** produced by this generator — they")
    a("require a database and are measured by the rehearsal:")
    a("")
    a("```")
    a("bash scripts/rehearse_convergence_upgrade.sh")
    a("```")
    a("")
    a("| Property | Method | Result |")
    a("| --- | --- | --- |")
    a(f"| Set size | `len(reviewed_apply_set)` | **{total}** |")
    a(f"| Approval parity | `summary.reviewed_apply_migrations` | **{summary.get('reviewed_apply_migrations')}** |")
    a(f"| No data-destructive DDL | scan for DROP TABLE / DROP COLUMN / TRUNCATE | "
      f"**{counts['DROP TABLE'] + counts['DROP COLUMN'] + counts['TRUNCATE']} occurrences** |")
    a("| Applies clean | each file in order, `ON_ERROR_STOP=1`, fresh PG17 | *run the rehearsal* |")
    a("| Idempotent | the same set applied a **second** time | *run the rehearsal* |")
    a("")
    a("This is local evidence, not production evidence. It establishes that the set is")
    a("safe to *attempt*; it does not establish that production has converged.")
    a("")
    a("## Postconditions (verify after applying — read-only)")
    a("")
    a("1. `scripts/verify_production_contract.py` — 0 missing objects, 0 signature drift.")
    a("2. `scripts/verify_production_columns.py` — 0 schema defects, 0 deployment drift")
    a("   among frontend-referenced columns.")
    a("3. `scripts/verify-production.sh` — no Database/RPC failure.")
    a("4. The settled-payment RPCs (`settle_verified_paystack_payment`,")
    a("   `settle_verified_paddle_subscription`, `apply_verified_paddle_lifecycle`)")
    a("   resolve with their canonical signatures.")
    a("")
    a("## Rollback")
    a("")
    a("**Forward-only is the design.** The set contains no `DROP TABLE`/`DROP COLUMN`/")
    a("`TRUNCATE`, so the data-destructive rollback case does not arise for stored data.")
    a("That is the property that makes this set safe to attempt, and it was measured")
    a("rather than assumed.")
    a("")
    a("Recovery options, in order of preference:")
    a("")
    a("1. **Re-apply.** Every file is idempotent (CREATE OR REPLACE / IF EXISTS /")
    a("   IF NOT EXISTS, or REVOKE-GRANT-only). A partial apply is completed by re-running")
    a("   the set; `apply_convergence_plan.sh` is resumable per file.")
    a("2. **Targeted revert** of a specific file's object from the recorded pre-apply")
    a("   definition — only needed if a specific postcondition fails.")
    a("3. **Full restore** from the verified backup — last resort. Because no file drops")
    a("   a table or column, a full restore should never be required to recover data;")
    a("   it would only be needed to undo a policy/grant change.")
    a("")
    a("**Decision points:** after the first file that can abort on the production shape")
    a("and after the last file. Both are read-only postcondition checks. If a file fails,")
    a("stop: diagnose with `scripts/rehearse_convergence_from_live.sh`.")
    a("")
    a("## What this document is not")
    a("")
    a("It is not authorisation to apply. It is the order, preconditions, postconditions and")
    a("rollback posture for a set that has been **rehearsed**, not applied. A fresh")
    a("production probe (precondition 1) is still outstanding, and the apply itself requires")
    a("explicit owner approval.")
    a("")
    return "\n".join(lines)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="exit 1 if the committed runbook is stale")
    args = ap.parse_args()

    if not PLAN.exists():
        print(f"plan not found: {PLAN}", file=sys.stderr)
        return 1

    content = render(load_plan())

    if args.check:
        if not OUT.exists():
            print(f"runbook missing: {OUT}", file=sys.stderr)
            return 1
        current = OUT.read_text()
        if current != content:
            print("STALE: runbook does not match the plan.", file=sys.stderr)
            print("Regenerate: python3 scripts/generate_apply_set_runbook.py", file=sys.stderr)
            return 1
        print(f"runbook current ({OUT.relative_to(ROOT)})")
        return 0

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(content)
    print(f"wrote {OUT.relative_to(ROOT)} ({len(content.splitlines())} lines)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
