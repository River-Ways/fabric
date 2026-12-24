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
  # Read-only replay of older evidence (requires external CONV_OUT):
  python3 scripts/plan_migration_convergence.py --json --allow-older-artifact
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

from provenance_artifacts import (  # noqa: E402
    PROBE_ARTIFACT,
    ProvenanceError,
    artifact_label,
    assert_candidate_in_history,
    load_artifact,
)

MIGRATIONS = ROOT / "supabase" / "migrations"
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

# Single source of truth, shared with validate_convergence_plan.py. Duplicating
# the list is what let the generator omit the repairs while the validator
# refused them — the two disagreed and no regenerated plan could ever pass.
try:
    from validate_convergence_plan import SECURITY_REPAIR_MIGRATIONS
except ImportError:  # pragma: no cover - script run outside scripts/
    SECURITY_REPAIR_MIGRATIONS = (
        "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql",
        "zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql",
        "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql",
        "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_create_audit_event_not_null_closure.sql",
        "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_internal_caller_guard_restoration.sql",
    )

# Migrations that carry an UPGRADE hazard the contract verifier CANNOT observe.
#
# The verifier probes from the client role, so it only sees what anon/authenticated
# can reach. record_financial_audit is a REVOKE'd internal sink: anon gets 42501
# whether the function is absent, correct, or carrying a stale parameter name, so
# it never enters the drift report. But live holds it as
# `(p_business_id, p_entity_type, p_entity_id, p_action, ...)` while the repo
# declares `p_event_type`, and `CREATE OR REPLACE FUNCTION` cannot rename a
# parameter — it raises `cannot change name of input parameter "p_action"` and
# ABORTS the apply mid-chain. Only an upgrade hits it; a fresh database is clean.
#
# Hand-maintained by necessity, not by preference: no client-role probe can see
# this class. Each entry must state the hazard it addresses, and adding one
# requires the same review as any other migration.
UPGRADE_HAZARD_MIGRATIONS: set[str] = {
    # Live parameter is p_action; repo declares p_event_type. Drops the stale
    # signature (guarded) before re-creating the canonical one.
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql",
}


def load(path: Path) -> dict:
    return json.loads(path.read_text())


def _rel(path: Path) -> str:
    """Path relative to ROOT, or the path as-is when it lies outside ROOT.

    The report paths are overridable by env var, and the guard tests point them
    at a temp directory. A bare `relative_to` raises there, so the generator
    crashed with a traceback and exit 1 — which the "empty plan" guard test
    happened to read as a pass. Recording the path honestly is both correct and
    what makes that test exercise the refusal it names.
    """
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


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


def build_plan(artifact: dict) -> dict:
    """Derive the plan from the committed probe artifact.

    The reports are reconstructed *from the artifact*, never from the plan. This
    one-directional flow (probe -> artifact -> plan) is the whole point of issue
    #614: a plan derived from its own output proves nothing.
    """
    verify = {
        "target": artifact.get("target"),
        "missing": artifact.get("missing", []),
        "drift": artifact.get("signature_drift", []),
        "unknown": artifact.get("unknown", []),
    }
    coldrift = {"column_drift": artifact.get("column_drift", [])}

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

    # Authorization/overload closures: a file named *closure* that references an
    # object the plan RESTORES.
    #
    # The original rule matched only SIGNATURE_DRIFT, so a closure file that also
    # installs the dependent policy/guard for a MISSING function was never pulled
    # in. Measured consequence: the `data_exports` table gate was restored while
    # the dependent `storage.objects` export policy -- defined in
    # `zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql`, which
    # references the missing `can_export_business_data` and is not itself a probed
    # object -- was left in place. The scoped-export journey then failed
    # `tests/database/30_export_authorization.sql` (exit 3) on a
    # production-equivalent database. CL-21 ("applying the set closes export
    # authorization") was therefore not true as written.
    #
    # Scope is deliberately narrow: function-shaped items only. Matching table
    # names produces false positives -- `business_branding` appears in two
    # unrelated closure files (`zz_rpc_tenant_guards_closure`,
    # `zz_rpc_role_authorization_closure`), which would add files that do not
    # restore anything the plan lost.
    closure_targets = {
        it["name"] for it in items
        if it["issue"] == "SIGNATURE_DRIFT"
        or (it["issue"] == "MISSING_OBJECT" and it["kind"] == "function")
    }
    closure_migrations: set[str] = set()
    if closure_targets:
        for f in MIGRATIONS.glob("*.sql"):
            if "closure" not in f.name:
                continue
            text = f.read_text(errors="ignore")
            if any(name in text for name in closure_targets):
                closure_migrations.add(f.name)

    # Table-privilege re-assertion closures.
    #
    # A reviewed migration that RESTRICTS table-level client privileges is not
    # self-sufficient in a partial apply. Migration filenames sort lexically and
    # '9' sorts after '2', so `998_create_all_missing_tables.sql` line 839
    # re-grants everything AFTER any dated migration:
    #
    #     GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public
    #       TO authenticated;
    #
    # In the full chain that silently reverses the restriction, so the app works
    # by accident and the boundary is never actually in force. In a partial set
    # it is the reverse: 998 never runs, the restriction holds, and the app's
    # real write payloads fail. Measured on `20260914190000_harden_mass_
    # assignment_column_privileges.sql`: on the drift-recovered database
    # Organization/Departments create, edit and delete returned
    # `permission denied for table departments`, and
    # tests/database/37_departments_duplicate_column_guard.sql failed.
    #
    # Rule: for every table a reviewed migration revokes privileges on, pull in
    # the `*closure*` migrations that ALSO revoke on that table. Those are the
    # files that re-assert the boundary after 998 and supply the compliant write
    # path (a guarded lifecycle RPC) the app needs. Derived from the tree, so a
    # future restriction is covered without editing this list by hand.
    #
    # This is NOT the table-name matching CL-26 rejected. That rule compared
    # bare identifiers and false-positived on `business_branding`, which appears
    # in `zz_rpc_tenant_guards_closure` / `zz_rpc_role_authorization_closure`
    # merely because those files re-declare a function that mentions it. This
    # rule requires an actual `REVOKE ... ON TABLE <name>` statement, so a file
    # that does not restrict the table's privileges cannot match. Verified: the
    # derived set contains only the org-unit closure (restricted_tables =
    # departments, teams, announcements), not the RPC-guard closures.
    restricted_tables: set[str] = set()
    for name in set(replayable) | set(repair_migrations):
        text = (MIGRATIONS / name).read_text(errors="ignore")
        for m in re.finditer(
            r"REVOKE\s+[^;]*?\bON\s+TABLE\s+(?:public\.)?\"?(\w+)\"?(?=\s|;|,|$)",
            text, re.IGNORECASE,
        ):
            restricted_tables.add(m.group(1).lower())

    boundary_closure_migrations: set[str] = set()
    if restricted_tables:
        for f in MIGRATIONS.glob("*.sql"):
            if "closure" not in f.name:
                continue
            text = f.read_text(errors="ignore")
            for m in re.finditer(
                r"REVOKE\s+[^;]*?\bON\s+TABLE\s+(?:public\.)?\"?(\w+)\"?(?=\s|;|,|$)",
                text, re.IGNORECASE,
            ):
                if m.group(1).lower() in restricted_tables:
                    boundary_closure_migrations.add(f.name)
                    break

    # Forward repairs close a privilege-escalation, entitlement or
    # audit-integrity defect. They are invisible to this generator by
    # construction: `items` is built from what the drift reports observed, and a
    # repair fixes code the drift never mentioned. Omitting them yields a plan
    # that is internally consistent, hash-verifiable and missing the security
    # work, so they are unioned in explicitly rather than derived.
    forward_repairs = {m for m in SECURITY_REPAIR_MIGRATIONS if (MIGRATIONS / m).exists()}

    # `derived` is what the reports justify; `reviewed` adds the repairs that no
    # report can justify. The two are tracked separately because the empty-set
    # refusal below must key on `derived`: unioning the repairs into the set
    # tested there would make it permanently non-empty and silently mask stale
    # or placeholder reports.
    derived = replayable | repair_migrations | closure_migrations

    # The reviewed, ordered command: every migration that must be applied and
    # nothing else. Filename order IS dependency order for this chain.
    # Both mechanisms are needed and neither subsumes the other:
    #   * forward_repairs / boundary_closure_migrations are invisible to the
    #     drift reports by construction;
    #   * UPGRADE_HAZARD_MIGRATIONS are invisible to a client-role probe, which
    #     cannot see a REVOKE'd internal sink at all.
    hazards = {f for f in UPGRADE_HAZARD_MIGRATIONS if (MIGRATIONS / f).exists()}
    reviewed = sorted(
        derived | forward_repairs | boundary_closure_migrations | hazards
    )

    plan = {
        "generated_from": {
            "probe_artifact": artifact_label(),
            "probe_artifact_sha256": artifact["artifact_sha256"],
            "candidate_sha": artifact["candidate_sha"],
            "candidate_tree_sha": artifact["candidate_tree_sha"],
            "project_ref": artifact.get("project_ref"),
            "captured_at": artifact.get("captured_at"),
        },
        "summary": {
            "items": len(items),
            "missing_objects": sum(1 for i in items if i["issue"] == "MISSING_OBJECT"),
            "signature_drift": sum(1 for i in items if i["issue"] == "SIGNATURE_DRIFT"),
            "column_drift_tables": sum(1 for i in items if i["issue"] == "COLUMN_DRIFT"),
            "bounded_replay_migrations": len(replayable),
            "repair_migrations": len(repair_migrations),
            "closure_migrations": len(closure_migrations),
            "closure_targets": sorted(closure_targets),
            "boundary_closure_migrations": len(boundary_closure_migrations),
            "boundary_closure_set": sorted(boundary_closure_migrations),
            "restricted_tables": sorted(restricted_tables),
            "reviewed_apply_migrations": len(reviewed),
            "upgrade_hazard_migrations": len(hazards),
            "upgrade_hazard_set": sorted(hazards),
        },
        "reviewed_apply_set": reviewed,
        "derived_apply_set": sorted(derived),
        "forward_repair_set": sorted(forward_repairs),
        "bounded_replay_set": sorted(replayable),
        "repair_migration_set": sorted(repair_migrations),
        "closure_migration_set": sorted(closure_migrations),
        "boundary_closure_migration_set": sorted(boundary_closure_migrations),
        "targeted_repair_tables": sorted(repair_tables),
        "items": items,
    }
    return plan


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Build a convergence plan from the committed probe artifact."
    )
    parser.add_argument("--json", action="store_true", help="print the generated plan as JSON")
    parser.add_argument(
        "--allow-older-artifact",
        action="store_true",
        help=(
            "allow a read-only replay of older committed evidence; requires --json "
            "and an explicit CONV_OUT outside the repository"
        ),
    )
    args = parser.parse_args()

    # This escape hatch exists only for the read-only reproducibility verifier.
    # Requiring JSON output and an external scratch path prevents it from
    # overwriting the reviewed plan. Approval and apply keep strict ancestry.
    if args.allow_older_artifact:
        if not args.json:
            parser.error("--allow-older-artifact requires --json")
        if not os.environ.get("CONV_OUT"):
            parser.error(
                "--allow-older-artifact requires an explicit CONV_OUT outside the repository"
            )
        try:
            OUT.resolve().relative_to(ROOT.resolve())
        except ValueError:
            pass
        else:
            parser.error("--allow-older-artifact requires CONV_OUT outside the repository")

    # Provenance gate (issue #614): the plan is derived ONLY from the committed,
    # self-hashed, candidate-bound probe artifact. If it is absent, stale or
    # tampered with, refuse with a distinct exit - never fall back to
    # reconstructing evidence from the plan itself.
    try:
        artifact = load_artifact()
        assert_candidate_in_history(artifact, allow_older=args.allow_older_artifact)
    except ProvenanceError as exc:
        print(f"REFUSED (provenance): {exc}", file=sys.stderr)
        return exc.code

    plan = build_plan(artifact)

    # Fail closed: an empty derived plan means "nothing to do", which cannot be
    # distinguished from "the reports were empty/stale". Keyed on `derived`, not
    # `reviewed` — the forward repairs are always in `reviewed`, so testing that
    # would make this guard permanently unreachable. Overwriting a reviewed plan
    # with a degenerate one would delete the approved apply set and the operator
    # would then apply nothing while believing convergence was done.
    if not plan.get("derived_apply_set"):
        print("REFUSED: derived plan is empty — nothing to converge this run.", file=sys.stderr)
        print(f"Refusing to overwrite {OUT.name}; inspect the reports and plan manually.", file=sys.stderr)
        return 1

    OUT.write_text(json.dumps(plan, indent=2, sort_keys=True) + "\n")

    if args.json:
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
    if plan["targeted_repair_tables"]:
        print()
        print("TARGETED REPAIR TABLES (the defining migration cannot add these;")
        print("a repair migration such as 20261016120000_convergence_residual_column_repair.sql does):")
        for t in plan["targeted_repair_tables"]:
            print(f"  {t}")
    print()
    print(f"written: {_rel(OUT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
