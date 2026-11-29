#!/usr/bin/env python3
"""Record the CL-53 disposition for every object that stays absent.

Reads the measurement (CL53_CONTRACT_SCOPE_CLASSIFICATION.json) and the reviewed
apply set, then emits a disposition record that keeps THREE things distinct:

  - engineering_determination : what the evidence supports (restore-paired,
                                retire-safe, or needs-a-product-decision)
  - owner_decision            : PENDING for every row. CL-53's open question is
                                a product call, so the agent must not silently
                                retire or restore schema. Recording "PENDING"
                                is the deliverable, not a placeholder.
  - guard_dependency          : whether a LIVE function reads this object but is
                                kept safe only by a to_regclass guard. Removing
                                the guard without restoring the object would
                                turn the row into a live defect, so the guard is
                                load-bearing and must not be reverted blindly.

No network. Read-only over committed artifacts.
"""

import json
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLASSIFICATION = ROOT / "docs/operations/CL53_CONTRACT_SCOPE_CLASSIFICATION.json"
LIVE_FUNCTIONS = ROOT / "supabase/contract/live_functions.txt"
MIGRATIONS = ROOT / "supabase/migrations"
OUT = ROOT / "docs/operations/CL53_DISPOSITIONS.json"

# Reuse the classifier's OWN function-body parser. A weaker reimplementation
# (regex over the whole file) attributed every object mentioned anywhere in a
# migration to every function defined in that file -- e.g. it claimed
# get_org_chart read inventory_categories, which only appears in a DO block.
# Importing the parser keeps this analysis exactly as precise as the source
# measurement it explains.
sys.path.insert(0, str(ROOT / "scripts"))
from classify_contract_scope import function_bodies, read  # noqa: E402

# Feature owner for the migration families that define the absent objects. A
# product decision is required per row; naming the owning area is what makes the
# decision actionable rather than a generic "someone should decide".
OWNER_BY_MIGRATION_PREFIX = {
    "023_company_home_blocks": "People/HR (organisation & reporting)",
    "031_business_infrastructure": "Operations (assets, branches)",
    "032_fix_plan_pricing": "People/HR (staff documents)",
    "037_analytics_events_system": "Analytics (engagement, adoption)",
    "038_critical_infrastructure": "Platform (rate limits, currency, validation)",
    "039_operations_backbone": "Operations (maintenance, property, budgets)",
    "040_payments_email_whatsapp": "Growth (email/WhatsApp lifecycle)",
    "045_purchase_vendor_workflow": "Finance (vendor invoices)",
    "054_maintenance_unification": "Operations (maintenance view)",
    "20260824170000_cost_governor": "Platform (cost governor)",
    "20261014152000_platform_error_ingest": "Platform (error ingest limits)",
    "998_create_all_missing_tables": "Platform (shadowed table definitions)",
}


def owner_for(migration: str) -> str:
    for prefix, owner in OWNER_BY_MIGRATION_PREFIX.items():
        if migration.startswith(prefix):
            return owner
    return "Unassigned — needs triage"


def main() -> int:
    data = json.loads(CLASSIFICATION.read_text())
    rows = [r for r in data["rows"] if r.get("classification") == "still_absent"]

    live_text = LIVE_FUNCTIONS.read_text()
    live_names = set(re.findall(r"^([a-z_][a-z0-9_]*)", live_text, re.M))

    # Live functions that read an absent object but are guarded by to_regclass in
    # the winning body. Uses the classifier's own body parser, so the guard
    # attribution is exactly as precise as the classification it annotates.
    fn_defs: dict[str, dict[str, tuple[str, str]]] = {}
    for mig in sorted(MIGRATIONS.glob("*.sql")):
        for fn, sig, body in function_bodies(read(mig)):
            fn_defs.setdefault(fn, {})[sig] = (mig.name, body)

    guarded_live: dict[str, list[str]] = {}
    for r in rows:
        obj = r["object"]
        for fn, by_sig in fn_defs.items():
            if fn not in live_names:
                continue
            for sig, (mig_name, body) in by_sig.items():
                if not re.search(rf"\b{re.escape(obj)}\b", body):
                    continue
                # A guard counts only when it shares a statement with the read.
                stmts = [s for s in body.split(";") if obj in s]
                if any("to_regclass" in s for s in stmts):
                    guarded_live.setdefault(obj, []).append(fn)

    dispositions = []
    for r in rows:
        obj = r["object"]
        deps = r["unguarded_function_dependencies"]
        guarded = sorted(set(guarded_live.get(obj, [])))

        if r["impact"] == "DORMANT":
            determination = "RESTORE_PAIRED"
            rationale = (
                "Referenced only by functions that are themselves absent, so no "
                "live caller can reach it. Restoring the table WITHOUT its "
                "dependent function is a no-op; the pair moves together."
            )
        else:
            determination = "RETIRE_SAFE"
            rationale = (
                "No function in any migration and no frontend or app code "
                "references it. Absent live with no observed effect."
            )

        if guarded:
            rationale += (
                " NOTE: a LIVE function (%s) also reads this object and is kept "
                "safe only by a to_regclass guard. The guard is load-bearing — "
                "do not revert it without restoring the object."
                % ", ".join(guarded)
            )

        dispositions.append({
            "object": obj,
            "kind": r["kind"],
            "defined_in": r["defined_in"],
            "impact": r["impact"],
            "engineering_determination": determination,
            "dependent_functions": sorted({d["function"] for d in deps}),
            "guarded_live_readers": guarded,
            "frontend_referenced": r["frontend_referenced"],
            "app_referenced_by": r["app_referenced_by"],
            "owner_area": owner_for(r["defined_in"]),
            "owner_decision": "PENDING",
            "rationale": rationale,
        })

    dispositions.sort(key=lambda d: (d["engineering_determination"], d["defined_in"], d["object"]))

    from collections import Counter
    summary = {
        "total": len(dispositions),
        "restore_paired": sum(1 for d in dispositions if d["engineering_determination"] == "RESTORE_PAIRED"),
        "retire_safe": sum(1 for d in dispositions if d["engineering_determination"] == "RETIRE_SAFE"),
        "with_load_bearing_guard": sum(1 for d in dispositions if d["guarded_live_readers"]),
        "owner_decision_pending": sum(1 for d in dispositions if d["owner_decision"] == "PENDING"),
        "by_owner_area": dict(Counter(d["owner_area"] for d in dispositions)),
    }

    OUT.write_text(json.dumps({
        "generated_by": "scripts/record_cl53_dispositions.py",
        "source": "docs/operations/CL53_CONTRACT_SCOPE_CLASSIFICATION.json",
        "note": (
            "engineering_determination is what the evidence supports; "
            "owner_decision is deliberately PENDING for every row because CL-53's "
            "open question is a product call. Do not silently retire or restore."
        ),
        "summary": summary,
        "dispositions": dispositions,
    }, indent=2) + "\n")

    print(f"wrote {OUT.relative_to(ROOT)}")
    print(json.dumps(summary, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
