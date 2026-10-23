#!/usr/bin/env python3
"""Classify production-vs-contract drift into actionable categories.

A raw difference count is not a defect count. 139 absent objects and 1,048
column differences include objects that are retired, environment-specific,
dependencies of other repairs, or errors in the contract itself. Applying a
migration for every difference would create objects nothing references.

Categories assigned per difference:
  MIGRATION_DEFINED   a repository migration creates it -> repairable by that file
  CONTRACT_ONLY       the contract records it but no migration creates it -> contract error
  RETIRED_IN_REPO     a migration explicitly drops it -> production is correct, contract is stale
  DEPENDENCY          absent only because a migration that creates it failed

Output: .artifacts/convergence-recovery/drift_classification.json
"""
import json, re, sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIG = ROOT / "supabase" / "migrations"
CONTRACT = ROOT / "supabase" / "contract" / "production_contract.json"
OUT = ROOT / ".artifacts" / "convergence-recovery"
OUT.mkdir(parents=True, exist_ok=True)

live_fns = {l.strip() for l in (OUT / "live_fns.txt").read_text().splitlines() if l.strip()}
live_rels = {l.split("|", 1)[0].strip() for l in (OUT / "live_rels.txt").read_text().splitlines() if "|" in l}

contract = json.loads(CONTRACT.read_text())
objects = contract["objects"]

# Build "what the migration set intends" from the fresh database, which is the
# result of applying all 490 migrations in order.
fresh_rels = {l.split("|", 1)[0].strip() for l in (OUT / "fresh_rels.txt").read_text().splitlines() if "|" in l}
fresh_fns = {l.strip() for l in (OUT / "fresh_fns.txt").read_text().splitlines() if l.strip()}

# Which migration creates a given object? Scan for CREATE statements.
creators = defaultdict(list)
droppers = defaultdict(list)
for path in sorted(MIG.glob("*.sql")):
    text = path.read_text(errors="replace")
    for m in re.finditer(r"CREATE\s+(?:OR\s+REPLACE\s+)?(?:TABLE|VIEW|MATERIALIZED\s+VIEW|FUNCTION|PROCEDURE)\s+(?:IF\s+NOT\s+EXISTS\s+)?(?:public\.)?\"?([a-zA-Z0-9_]+)\"?", text, re.I):
        creators[m.group(1).lower()].append(path.name)
    for m in re.finditer(r"DROP\s+(?:TABLE|VIEW|MATERIALIZED\s+VIEW|FUNCTION|PROCEDURE)\s+(?:IF\s+EXISTS\s+)?(?:public\.)?\"?([a-zA-Z0-9_]+)\"?", text, re.I):
        droppers[m.group(1).lower()].append(path.name)

def classify_object(obj):
    name, kind = obj["name"], obj["kind"]
    low = name.lower()
    if kind == "function":
        absent = name not in live_fns
        intended = name in fresh_fns
    elif kind in ("table", "view"):
        absent = name not in live_rels
        intended = name in fresh_rels
    else:  # bucket: not a pg_catalog object
        return {"category": "STORAGE_BUCKET", "reason": "checked via Storage API, not pg_catalog"}
    if not absent:
        return None
    if low in droppers and low not in creators:
        return {"category": "RETIRED_IN_REPO",
                "reason": f"dropped by {droppers[low][:2]} and never recreated"}
    if low in creators:
        return {"category": "MIGRATION_DEFINED",
                "reason": f"created by {creators[low][:3]}",
                "in_fresh_db": intended}
    if not intended:
        return {"category": "CONTRACT_ONLY",
                "reason": "contract records it but no migration creates it"}
    return {"category": "DEPENDENCY",
            "reason": "intended by migrations but absent from production"}

missing = []
for o in objects:
    c = classify_object(o)
    if c:
        missing.append({**{k: o[k] for k in ("kind", "name", "defined_in", "security_sensitive")}, **c})

print("== absent contract objects, classified ==")
by_cat = Counter(m["category"] for m in missing)
for cat, n in by_cat.most_common():
    print(f"  {cat:20} {n}")
print(f"  {'TOTAL':20} {len(missing)}")

print("\n== MIGRATION_DEFINED and present in a fresh DB (repairable) ==")
rep = [m for m in missing if m["category"] == "MIGRATION_DEFINED" and m.get("in_fresh_db")]
print(f"  count: {len(rep)}")
print("\n== MIGRATION_DEFINED but NOT in fresh DB (needs investigation) ==")
odd = [m for m in missing if m["category"] == "MIGRATION_DEFINED" and not m.get("in_fresh_db")]
for m in odd[:15]:
    print(f"  {m['kind']:9} {m['name']:42} {m['reason']}")

print("\n== CONTRACT_ONLY (contract errors, not production gaps) ==")
for m in [x for x in missing if x["category"] == "CONTRACT_ONLY"][:15]:
    print(f"  {m['kind']:9} {m['name']:42} <- {m['defined_in']}")

(OUT / "drift_classification.json").write_text(json.dumps(
    {"absent_objects": missing, "by_category": dict(by_cat)}, indent=2) + "\n")
print(f"\nwrote {OUT/'drift_classification.json'}")
