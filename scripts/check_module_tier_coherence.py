#!/usr/bin/env python3
"""Module ↔ tier ↔ price coherence (commercial contract, P0).

The defect this prevents
------------------------
`pricing_tiers` (what a customer is SOLD) and `module_plan_tiers` (what the
module gate ALLOWS) were authored independently and silently disagreed:

  * plan 'free'    -> tier 0 -> 0 modules, while `has_feature()` returned true
                      for every feature during the 7-day trial
  * plan 'starter' -> published "Core CRM & deals", but the gate denied CRM
  * plan 'pro'     -> same tier as plan 'team', so a 4x price bought the same
                      product

That is a money-contract violation: the customer pays for a capability the
product refuses to open. This check fails the build when the two ladders stop
being coherent, so the drift cannot reappear unnoticed.

What it asserts
---------------
1. Every module's `min_plan_tier` is a rung that exists on the price ladder.
2. The rung→module ladder is non-decreasing with price: a more expensive plan
   never unlocks fewer modules than a cheaper one.
3. Plan→tier is strictly increasing with price (no two prices share a rung).
4. Capabilities named in a tier's published feature list are unlocked at or
   below that tier (e.g. "Core CRM & deals" on Starter must open 'crm').
5. Free (tier 0) is a usable product: at least one real module is unlocked.

Sources parsed (text, so it runs without a database):
  * the LAST definition of resolve_plan_tier in migration order (it wins)
  * the LAST definition of the module_plan_tiers seed in migration order
  * the pricing_tiers seed order (the price ladder)

Exit code: 0 = coherent, 1 = violation.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"

# Published catalogue vocabulary, in price order (lowest first).
PRICE_ORDER = ["starter", "team", "business", "pro", "scale"]

# Capability keyword -> module_key. Derived from the published tier feature
# strings; used by assertion 4.
FEATURE_KEYWORDS = {
    "crm": "crm",
    "invoicing": "finance",
    "tasks": "tasks",
    "approval": "approvals",
    "capture": "crm",
    "department": "hr",
    "inventory": "inventory",
    "committees": "cockpit",
    "okr": "cockpit",
    "intelligence": "intelligence",
    "risk": "reality_gap",
    "sso": "sso",
    "custom roles": "security",
    "subsidiary": "multi_company",
    "audit trail": "self_audit",
}


def migration_files():
    return sorted(MIGRATIONS.glob("*.sql"))


def last_match(pattern, flags=0):
    """Return the LAST match across all migrations in filename order."""
    found = None
    for path in migration_files():
        text = path.read_text(errors="ignore")
        for m in re.finditer(pattern, text, flags):
            found = (m, path.name)
    return found


def parse_scale():
    """plan_code -> tier, from the winning resolve_plan_tier definition."""
    hit = last_match(r"CASE v_plan(.*?)END", re.S | re.I)
    if not hit:
        return None, None
    block, src = hit
    tiers = {}
    for plan, tier in re.findall(r"WHEN\s+'([a-z_]+)'\s+THEN\s+(\d+)", block.group(1), re.I):
        tiers[plan.lower()] = int(tier)
    return tiers, src


def parse_module_tiers():
    """module_key -> min_plan_tier, from the winning seed INSERT."""
    # Find the last INSERT INTO module_plan_tiers ... VALUES (...) block.
    hit = last_match(
        r"INSERT INTO\s+(?:public\.)?module_plan_tiers[^;]*?VALUES(.*?);",
        re.S | re.I,
    )
    if not hit:
        return None, None
    block, src = hit
    modules = {}
    for key, tier in re.findall(r"\(\s*'([a-z_]+)'\s*,\s*(\d+)", block.group(1)):
        modules[key] = int(tier)
    return modules, src


def parse_price_ladder():
    """plan_code order from the pricing_tiers seed (display_order asc)."""
    hit = last_match(
        r"INSERT INTO\s+(?:public\.)?pricing_tiers[^;]*?VALUES(.*?);",
        re.S | re.I,
    )
    if not hit:
        return None, None
    block, src = hit
    rows = re.findall(r"\(\s*'([a-z_]+)'", block.group(1))
    ordered = [r for r in rows if r in PRICE_ORDER]
    # preserve first-seen order, which the seed writes in price order
    seen, ladder = set(), []
    for r in ordered:
        if r not in seen:
            seen.add(r)
            ladder.append(r)
    return ladder, src


def parse_tier_features():
    """plan_code -> set of published feature phrases."""
    hit = last_match(r"INSERT INTO\s+(?:public\.)?pricing_tiers[^;]*?VALUES(.*?);", re.S | re.I)
    if not hit:
        return {}
    feats = {}
    for m in re.finditer(r"\(\s*'([a-z_]+)'\s*,.*?ARRAY\[(.*?)\]", hit[0].group(1), re.S | re.I):
        plan = m.group(1)
        feats[plan] = [s.strip().strip("'") for s in m.group(2).split(",") if s.strip()]
    return feats


def main():
    problems = []

    tiers, tier_src = parse_scale()
    modules, mod_src = parse_module_tiers()
    ladder, price_src = parse_price_ladder()

    if not tiers:
        return {"status": "UNKNOWN", "detail": "resolve_plan_tier CASE not parsed"}
    if not modules:
        return {"status": "UNKNOWN", "detail": "module_plan_tiers seed not parsed"}
    if not ladder:
        return {"status": "UNKNOWN", "detail": "pricing_tiers seed not parsed"}

    # --- 1/3. plan -> tier must be strictly increasing along the price ladder
    seq = [(p, tiers.get(p)) for p in ladder]
    missing = [p for p, t in seq if t is None]
    if missing:
        problems.append(f"plans absent from resolve_plan_tier: {missing}")
    present = [(p, t) for p, t in seq if t is not None]
    for (p1, t1), (p2, t2) in zip(present, present[1:]):
        if t2 <= t1:
            problems.append(
                f"tier does not increase from '{p1}'(tier {t1}) to '{p2}'(tier {t2})"
            )

    # --- 1. every module tier must be a real rung.
    # 'free' is a legitimate rung but is not a paid catalogue row, so the set
    # of reachable tiers is every tier any plan resolves to.
    rungs = set(tiers.values())
    for key, t in sorted(modules.items()):
        if t not in rungs:
            problems.append(f"module '{key}' requires tier {t}, which no plan reaches")

    # --- 2. module ladder non-decreasing with price
    def unlocked(plan):
        t = tiers.get(plan)
        return sum(1 for v in modules.values() if v <= t) if t is not None else 0

    for p1, p2 in zip(ladder, ladder[1:]):
        u1, u2 = unlocked(p1), unlocked(p2)
        if u2 < u1:
            problems.append(
                f"'{p2}' (costlier) unlocks {u2} modules but '{p1}' unlocks {u1}"
            )

    # --- 4. published capability phrases must be open at that tier
    feats = parse_tier_features()
    for plan in ladder:
        tier = tiers.get(plan)
        if tier is None:
            continue
        for phrase in feats.get(plan, []):
            low = phrase.lower()
            for kw, module_key in FEATURE_KEYWORDS.items():
                if kw in low:
                    need = modules.get(module_key)
                    if need is not None and need > tier:
                        problems.append(
                            f"'{plan}' publishes \"{phrase}\" but "
                            f"'{module_key}' requires tier {need} > {tier}"
                        )

    # --- 5. free must be a usable product
    free_unlocked = unlocked("free")
    if free_unlocked < 1:
        problems.append("Free (tier 0) unlocks no modules — Free is not a usable product")

    if problems:
        return {
            "status": "FAIL",
            "detail": "; ".join(problems[:8]),
            "sources": {"tiers": tier_src, "modules": mod_src, "prices": price_src},
        }
    return {
        "status": "PASS",
        "detail": (
            f"{len(modules)} modules coherent across {len(present)} tiers; "
            f"free unlocks {free_unlocked}"
        ),
    }


if __name__ == "__main__":
    import json

    result = main()
    print(json.dumps(result, indent=2))
    sys.exit(0 if result["status"] == "PASS" else 1)
