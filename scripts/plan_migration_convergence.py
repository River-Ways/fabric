#!/usr/bin/env python3
"""plan_migration_convergence.py — turn observed production drift into a
reviewed, bounded, dependency-ordered migration set.

Reads the drift reports produced by the production verifiers
(`supabase/contract/verification_report.json`,
`supabase/contract/column_drift_report.json`) and answers, per item:

  * which committed migration defines the object/column;
  * whether replaying that migration is SAFE (additive / idempotent) or
    NEEDS_REVIEW (contains destructive DDL, or is a no-op on an existing
    table because it declares the table with CREATE TABLE IF NOT EXISTS);
  * whether the item needs a targeted repair migration instead of a replay.

Outputs `supabase/contract/convergence_plan.json` and prints a human table.

This is a planning tool. It never connects to a database and never applies
anything.

Usage:
  python3 scripts/plan_migration_convergence.py
  python3 scripts/plan_migration_convergence.py --json
"""
from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
VERIFY = Path(os.environ.get("CONV_VERIFY", str(ROOT / "supabase" / "contract" / "verification_report.json")))
COLDRIFT = Path(os.environ.get("CONV_COLDRIFT", str(ROOT / "supabase" / "contract" / "column_drift_report.json")))
OUT = Path(os.environ.get("CONV_OUT", str(ROOT / "supabase" / "contract" / "convergence_plan.json")))

# Destructive statements that make a blind replay unsafe on a live database.
DESTRUCTIVE = re.compile(
    r"\b(drop\s+table|drop\s+schema|truncate|delete\s+from\s+public\.\w+\s*;)",
    re.IGNORECASE,
)
# Marker: the migration declares a table with CREATE TABLE IF NOT EXISTS.
# On a hand-managed production DB where the table already exists under a
# different shape, this is a SILENT NO-OP — it never adds the missing columns.
CT_INE = re.compile(r"create\s+table\s+if\s+not\s+exists\s+(?:public\.)?(\w+)", re.IGNORECASE)

RANK = {"SAFE": 0, "NEEDS_REVIEW": 1, "TARGETED_REPAIR_REQUIRED": 2}

# Security closures that harden the BODIES of functions which already exist in
# production. Object-level drift detection CANNOT see them: the function is
# present, the signature matches, only the authorization guard inside the body is
# missing. A drift-driven plan therefore omits them, and applying that plan would
# deploy an incomplete security closure while every gate reported green.
#
# These are applied UNCONDITIONALLY, on every convergence run, in addition to the
# drift-driven set. Each must be idempotent (CREATE OR REPLACE + guarded REVOKE).
# The list is the single source of truth; `check_closure_function_guards.py`
# verifies each file exists and still carries its guards, and the approved
# snapshot pins it so it cannot be dropped after review.
MANDATORY_SECURITY_CLOSURES = [
    # Red-team resource-ownership closure (BOLA/IDOR): 20 SECURITY DEFINER RPCs
    # plus the anon-session hole in is_business_member().
    "zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql",
    # Public booking surface lockdown: anon exposure of the booking RPCs.
    "zzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_surface_lockdown.sql",
]


def mandatory_closures() -> list[str]:
    """Declared security closures, validated to exist in the tree.

    Fail closed: a declared closure that is not present is a hard error, never a
    silently smaller apply set.
    """
    missing = [n for n in MANDATORY_SECURITY_CLOSURES if not (MIGRATIONS / n).exists()]
    if missing:
        raise SystemExit(
            "REFUSED: mandatory security closure(s) declared but not in the tree: "
            + ", ".join(missing)
        )
    return list(MANDATORY_SECURITY_CLOSURES)


def load(path: Path) -> dict:
    return json.loads(path.read_text())


def migration_path(name: str) -> Path:
    return MIGRATIONS / name


def classify_migration(name: str) -> dict:
    """Return the replay-safety classification for a defining migration."""
    p = migration_path(name)
    if not p.exists():
        return {
            "replay_safety": "DEFINING_MIGRATION_NOT_FOUND",
            "reasons": [f"{name} is not present in supabase/migrations/"],
            "declares_tables_if_not_exists": [],
        }
    text = p.read_text(errors="ignore")
    reasons: list[str] = []
    safety = "SAFE"

    hit = DESTRUCTIVE.search(text)
    if hit:
        safety = "NEEDS_REVIEW"
        reasons.append(f"contains destructive DDL: {hit.group(0).strip()[:60]}")

    tables_ine = sorted({t.lower() for t in CT_INE.findall(text)})
    if tables_ine:
        # Not destructive by itself, but on an existing table it cannot add
        # missing columns — the exact failure mode that produced column drift.
        if safety == "SAFE":
            safety = "NEEDS_REVIEW"
        reasons.append(
            "declares table(s) with CREATE TABLE IF NOT EXISTS "
            f"({', '.join(tables_ine[:4])}) — a no-op when the table already exists"
        )
    if not reasons:
        reasons.append("additive/idempotent (CREATE OR REPLACE / IF NOT EXISTS / ALTER ADD COLUMN)")
    return {
        "replay_safety": safety,
        "reasons": reasons,
        "declares_tables_if_not_exists": tables_ine,
    }


def build_plan() -> dict:
    verify = load(VERIFY) if VERIFY.exists() else {}
    coldrift = load(COLDRIFT) if COLDRIFT.exists() else {}

    items: list[dict] = []

    for m in verify.get("missing", []):
        cls = classify_migration(m["defined_in"])
        items.append({
            "kind": m["kind"],
            "name": m["name"],
            "issue": "MISSING_OBJECT",
            "defined_in": m["defined_in"],
            "security_sensitive": m.get("security_sensitive", False),
            **cls,
        })

    for d in verify.get("drift", []):
        cls = classify_migration(d["defined_in"])
        items.append({
            "kind": d["kind"],
            "name": d["name"],
            "issue": "SIGNATURE_DRIFT",
            "defined_in": d["defined_in"],
            "security_sensitive": d.get("security_sensitive", False),
            "manifest_signature": d.get("drift", {}).get("manifest"),
            "live_params": d.get("drift", {}).get("live_params"),
            **cls,
        })

    # Column drift: a reading of the same fact as the function-list probe.
    # Collapse to one plan item per table.
    by_table: dict[str, dict] = {}
    for c in coldrift.get("column_drift", []):
        t = c["table"]
        entry = by_table.setdefault(t, {
            "kind": "table",
            "name": t,
            "issue": "COLUMN_DRIFT",
            "defined_in": c["defined_in"],
            "columns": [],
            "security_sensitive": False,
            "sources": set(),
        })
        entry["columns"].append(c["column"])
        entry["sources"].add(c["defined_in"])
    for t, entry in sorted(by_table.items()):
        # A column fix is NOT a migration replay when the defining migration
        # declares the table with IF NOT EXISTS — that would be a no-op. It is
        # a targeted ADD COLUMN repair. Classify by every source migration.
        classes = [classify_migration(s) for s in sorted(entry["sources"])]
        worst = max(classes, key=lambda c: RANK.get(c["replay_safety"], 9))
        declares = any(c["declares_tables_if_not_exists"] for c in classes)
        if declares:
            safety = "TARGETED_REPAIR_REQUIRED"
            reason = ("the defining migration declares the table with "
                      "CREATE TABLE IF NOT EXISTS, so replaying it cannot add "
                      "the missing columns; a targeted ALTER TABLE ADD COLUMN "
                      "IF NOT EXISTS repair is required")
        else:
            safety = worst["replay_safety"]
            reason = "; ".join(dict.fromkeys(r for c in classes for r in c["reasons"]))
        entry["sources"] = sorted(entry["sources"])
        entry["defined_in"] = entry["sources"]
        entry["replay_safety"] = safety
        entry["reasons"] = [reason]
        items.append(entry)

    # Bounded dependency-ordered apply set: the defining migrations that are
    # genuinely replayable, in filename (dependency) order. Items needing a
    # targeted repair are excluded — a repair migration is authored instead.
    replayable: set[str] = set()
    repair_tables: list[str] = []
    for it in items:
        if it["replay_safety"] == "TARGETED_REPAIR_REQUIRED":
            repair_tables.append(it["name"])
            continue
        if it["replay_safety"] in ("SAFE", "NEEDS_REVIEW"):
            src = it["defined_in"]
            for s in ([src] if isinstance(src, str) else src):
                replayable.add(s)

    # Repair migrations: any committed migration that ALTER-ADDs one of the
    # drifted columns. These are the files that actually land the columns (the
    # defining migration cannot, because of CREATE TABLE IF NOT EXISTS).
    drifted_cols = [
        (i["name"], c)
        for i in items if i["issue"] == "COLUMN_DRIFT"
        for c in i.get("columns", [])
    ]
    repair_migrations: set[str] = set()
    for f in MIGRATIONS.glob("*.sql"):
        text = f.read_text(errors="ignore")
        for table, col in drifted_cols:
            if re.search(
                rf"ALTER\s+TABLE\s+(?:public\.)?{re.escape(table)}\s+ADD\s+COLUMN\s+IF\s+NOT\s+EXISTS\s+{re.escape(col)}\b",
                text, re.IGNORECASE,
            ):
                repair_migrations.add(f.name)
                break

    # Overload/signature closures: files that resolve a recorded signature drift.
    closure_migrations: set[str] = set()
    for it in items:
        if it["issue"] == "SIGNATURE_DRIFT":
            for f in MIGRATIONS.glob("*.sql"):
                if "closure" in f.name and it["name"] in f.read_text(errors="ignore"):
                    closure_migrations.add(f.name)

    # Mandatory security closures (body hardening invisible to drift detection).
    # Added to BOTH the ordered apply set and a separate, pinned key so a reviewer
    # can see at a glance that the security closure is present.
    mandatory = mandatory_closures()
    drift_derived = replayable | repair_migrations | closure_migrations

    # The reviewed, ordered command: every migration that must be applied and
    # nothing else. Filename order IS dependency order for this chain. The
    # mandatory security closures are UNIONED in unconditionally — a drift-driven
    # plan can never omit them.
    reviewed = sorted(drift_derived | set(mandatory))

    plan = {
        "generated_from": {
            "verification_report": _display(VERIFY),
            "column_drift_report": _display(COLDRIFT),
        },
        "summary": {
            "items": len(items),
            "missing_objects": sum(1 for i in items if i["issue"] == "MISSING_OBJECT"),
            "signature_drift": sum(1 for i in items if i["issue"] == "SIGNATURE_DRIFT"),
            "column_drift_tables": sum(1 for i in items if i["issue"] == "COLUMN_DRIFT"),
            "bounded_replay_migrations": len(replayable),
            "repair_migrations": len(repair_migrations),
            "closure_migrations": len(closure_migrations),
            "mandatory_security_closures": len(mandatory),
            "drift_derived_migrations": len(drift_derived),
            "reviewed_apply_migrations": len(reviewed),
        },
        "reviewed_apply_set": reviewed,
        "mandatory_security_closure_set": sorted(mandatory),
        "bounded_replay_set": sorted(replayable),
        "repair_migration_set": sorted(repair_migrations),
        "closure_migration_set": sorted(closure_migrations),
        "targeted_repair_tables": sorted(repair_tables),
        "items": items,
    }
    return plan


def _display(path: Path) -> str:
    """Repo-relative label for a path, or the absolute path when it is outside
    the repository.

    `Path.relative_to` raises ValueError for a path outside ROOT, which would
    surface as an unhandled traceback in the plan's provenance fields. Falling
    back to the absolute path keeps the plan readable; the paths are validated
    separately by `_require_in_repo`.
    """
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def _require_in_repo(label: str, path: Path) -> str | None:
    """Return an error string when a report path is not inside the repository.

    The plan records report paths relative to ROOT, so an out-of-tree path is a
    configuration error the operator must fix — reported plainly, never as a
    Python traceback.
    """
    try:
        path.resolve().relative_to(ROOT)
    except ValueError:
        return f"{label} is outside the repository: {path} (must live under {ROOT})"
    return None


def placeholder_reports() -> list[str]:
    """Report files still carrying the committed placeholder target.

    The verifier reports ship as placeholders (`target: https://example.supabase.co`).
    Planning from them yields an empty set, so this is distinguished from a
    genuinely clean database before anything is derived.
    """
    bad = []
    for label, path in (("verification_report", VERIFY), ("column_drift_report", COLDRIFT)):
        oob = _require_in_repo(label, path)
        if oob:
            bad.append(oob)
            continue
        if not path.exists():
            bad.append(f"{label} missing")
            continue
        target = str(load(path).get("target", ""))
        if target in ("", "https://example.supabase.co", "example.supabase.co"):
            bad.append(f"{label} target={target or '(empty)'}")
    return bad


def main() -> int:
    bad = placeholder_reports()
    if bad:
        print("REFUSED: drift reports are unusable (placeholder, missing, or outside the repository):", file=sys.stderr)
        for b in bad:
            print(f"  - {b}", file=sys.stderr)
        print("Run the production verifiers first; do not plan from placeholder or out-of-tree reports.", file=sys.stderr)
        return 2

    plan = build_plan()

    # Fail closed: an empty DRIFT-DERIVED plan means "nothing to converge", which
    # cannot be distinguished from "the reports were empty/stale". Overwriting a
    # reviewed plan with a degenerate one would delete the approved apply set and
    # the operator would then apply nothing while believing convergence was done.
    # The mandatory security closures are excluded from this guard: they are
    # applied on every run by design, and refusing to emit them would be the very
    # omission this tooling exists to prevent.
    if not plan.get("reviewed_apply_set") or plan["summary"]["drift_derived_migrations"] == 0:
        print("REFUSED: derived plan is empty — nothing to converge this run.", file=sys.stderr)
        print(f"Refusing to overwrite {OUT.name}; inspect the reports and plan manually.", file=sys.stderr)
        return 1

    OUT.write_text(json.dumps(plan, indent=2, sort_keys=True) + "\n")

    if "--json" in sys.argv:
        print(json.dumps(plan, indent=2, sort_keys=True))
        return 0

    s = plan["summary"]
    print("=" * 78)
    print("CONVERGENCE PLAN")
    print("=" * 78)
    print(f"  items: {s['items']}  "
          f"(missing={s['missing_objects']} drift={s['signature_drift']} "
          f"column_tables={s['column_drift_tables']})")
    print(f"  bounded replay migrations: {s['bounded_replay_migrations']}")
    print()

    print(f"{'ISSUE':<16}{'OBJECT':<34}{'SAFETY':<26}DEFINED IN")
    for it in plan["items"]:
        src = it["defined_in"]
        src_s = src if isinstance(src, str) else ",".join(src)
        print(f"{it['issue']:<16}{it['name']:<34}{it['replay_safety']:<26}{src_s[:40]}")
        for r in it.get("reasons", []):
            print(f"{'':<16}  - {r[:110]}")
    print()
    print("REVIEWED APPLY SET (filename = dependency order — apply EXACTLY these,")
    print("in this order, and nothing else; stop on the first unexpected failure):")
    for m in plan["reviewed_apply_set"]:
        print(f"  {m}")
    print()
    print(f"  bounded replays : {plan['summary']['bounded_replay_migrations']}")
    print(f"  column repairs  : {plan['summary']['repair_migrations']}")
    print(f"  closures        : {plan['summary']['closure_migrations']}")
    print(f"  mandatory security closures: {plan['summary']['mandatory_security_closures']} "
          "(applied unconditionally — cannot be omitted by drift detection)")
    if plan["targeted_repair_tables"]:
        print()
        print("TARGETED REPAIR TABLES (the defining migration cannot add these;")
        print("a repair migration such as 20261016120000_convergence_residual_column_repair.sql does):")
        for t in plan["targeted_repair_tables"]:
            print(f"  {t}")
    print()
    print(f"written: {_display(OUT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
