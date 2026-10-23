#!/usr/bin/env python3
"""Emit a manifest for the convergence plan: checksums, provenance and
dependency requirements.

A plan that is applied in production must be identifiable afterwards. This
records what was measured, what was generated, and how to tell whether a given
artifact is the one that was reviewed.

Usage: emit_convergence_manifest.py
"""
import hashlib, json, subprocess, sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REC = ROOT / ".artifacts" / "convergence-recovery"
PLAN = REC / "plan"


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    manifest = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "generator": "scripts/generate_convergence_plan.py",
        "purpose": "Reconcile production schema to the intended contract state.",
        "authorization": "NOT AUTHORIZED for production. Rehearsal only.",
        "inputs": {},
        "plan": {},
        "prerequisites": {},
        "known_limitations": [],
    }

    # Inputs: the dump the baseline was restored from, and the contract.
    dump = REC / "prod_schema.sql"
    if dump.exists():
        manifest["inputs"]["production_schema_dump"] = {
            "path": str(dump.relative_to(ROOT)),
            "sha256": sha256(dump),
            "bytes": dump.stat().st_size,
        }
    contract = ROOT / "supabase" / "contract" / "production_contract.json"
    if contract.exists():
        c = json.loads(contract.read_text())
        kinds = {}
        for o in c["objects"]:
            kinds[o["kind"]] = kinds.get(o["kind"], 0) + 1
        manifest["inputs"]["contract"] = {
            "path": str(contract.relative_to(ROOT)),
            "sha256": sha256(contract),
            "objects": len(c["objects"]),
            "by_kind": kinds,
        }

    # Plan stages, with counts taken from the files themselves.
    for p in sorted(PLAN.glob("*.sql")):
        text = p.read_text()
        manifest["plan"][p.name] = {
            "sha256": sha256(p),
            "bytes": p.stat().st_size,
            "statements": sum(1 for l in text.splitlines()
                              if l.strip() and not l.strip().startswith("--")),
        }
    for p in sorted(PLAN.glob("*.list")):
        manifest["plan"][p.name] = {
            "sha256": sha256(p),
            "entries": len([l for l in p.read_text().splitlines() if l.strip()]),
        }
    br = PLAN / "01_backfill_review.txt"
    if br.exists():
        manifest["plan"]["01_backfill_review.txt"] = {
            "sha256": sha256(br),
            "entries": len([l for l in br.read_text().splitlines()
                            if l.strip() and not l.startswith(("Columns", "three", "a business", "Each"))]),
        }

    # Extension prerequisites, read from the generated stage.
    pre = PLAN / "00_prereq_extensions.sql"
    if pre.exists():
        import re
        manifest["prerequisites"]["extensions"] = re.findall(
            r"CREATE EXTENSION IF NOT EXISTS (\w+)", pre.read_text())
        manifest["prerequisites"]["dependency_order"] = [
            "00_prereq_extensions  (extensions, before anything typed with them)",
            "01_add_columns         (tables exist; ALTER TABLE ADD COLUMN)",
            "02_add_tables          (tables and views; guarded constraints)",
            "03_add_functions       (topologically ordered)",
            "repeat 00..03 until a pass changes nothing (circular table/function deps)",
        ]

    # Rehearsal evidence, if present.
    ev = {}
    rcf = REC / "populated_rowcounts.txt"
    if rcf.exists():
        ev["populated_tables"] = len([l for l in rcf.read_text().splitlines() if l.strip()])
        ev["populated_rows"] = sum(int(l.split("\t")[1]) for l in rcf.read_text().splitlines() if l.strip())
    bk = REC / "backup" / "avenize_pop_full.dump"
    if bk.exists():
        ev["backup_dump_sha256"] = sha256(bk)
        ev["backup_dump_bytes"] = bk.stat().st_size
    manifest["rehearsal_evidence"] = ev

    manifest["known_limitations"] = [
        "Rehearsal used generated fixtures, not production data. Relationships, "
        "row presence and multi-tenancy are reproduced; production value "
        "distributions are not.",
        "259 columns in the intended state differ from production in type, "
        "nullability or default. The plan adds absent objects and does not alter "
        "existing columns, so those remain and each needs a reviewed ALTER.",
        "35 of those are type changes, including timestamptz -> timestamp, which "
        "discards timezone information, and numeric -> int4, which can truncate.",
        "The 59 NOT NULL-without-default columns are backfilled with "
        "type-appropriate placeholders. These are not business-correct values "
        "and are listed in 01_backfill_review.txt for review.",
        "Only 15 of the 30 tables carrying that hazard could be populated by the "
        "fixture generator; the other 15 were unseeded, so the backfill path is "
        "untested on them.",
    ]

    out = REC / "convergence_manifest.json"
    out.write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"manifest written: {out}")
    print(json.dumps({k: manifest[k] for k in ("prerequisites", "rehearsal_evidence")}, indent=2))
    print("\nplan:")
    for k, v in manifest["plan"].items():
        print(f"  {k:28} {v.get('statements', v.get('entries','?')):>5} items  {v['sha256'][:16]}")


if __name__ == "__main__":
    main()
