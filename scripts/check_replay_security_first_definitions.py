#!/usr/bin/env python3
"""Static fail-closed contracts for replay-sensitive first definitions.

This is a source guard, not a substitute for PostgreSQL 15/17 replay or RLS
role probes. It prevents known early migrations from reintroducing the two
security regressions found by the 2026-11-20 disposable replay.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"


def read(name: str) -> str:
    path = MIGRATIONS / name
    if not path.is_file():
        raise AssertionError(f"missing migration: {name}")
    return path.read_text(encoding="utf-8")


def require(label: str, condition: bool) -> None:
    if not condition:
        raise AssertionError(label)
    print(f"PASS {label}")


def drop_precedes_create(sql: str, name: str, table: str) -> bool:
    drop = re.search(
        rf'DROP\s+POLICY\s+IF\s+EXISTS\s+"?{re.escape(name)}"?\s+ON\s+(?:public\.)?{re.escape(table)}\s*;',
        sql, re.IGNORECASE,
    )
    create = re.search(
        rf'CREATE\s+POLICY\s+"?{re.escape(name)}"?',
        sql, re.IGNORECASE,
    )
    return bool(drop and create and drop.start() < create.start())


def main() -> int:
    xp = read("041_business_insert_policy.sql")
    rls = read("074_critical_rls_fix.sql")
    triggers = read("059_event_emitter_triggers.sql")
    intelligence = read("20260101000006_applied_intelligence.sql")
    memory = read("20260818230000_business_memory_recall.sql")
    trials = read("20260902140000_enforce_individual_seven_day_trials_and_feature_gate.sql")
    fallback = read("zz_live_console_drift_reconciliation.sql")

    require("041 never disables RLS", not re.search(r"ALTER\s+TABLE\s+(?:public\.)?\w+\s+DISABLE\s+ROW\s+LEVEL\s+SECURITY", xp, re.I))
    require("041 creates no permissive core-table policy", not re.search(r'CREATE\s+POLICY\s+"Allow all on (businesses|staff|branding|user_xp)"', xp, re.I))
    require("041 grants no anon access to core tables", not re.search(r"GRANT\s+ALL\s+ON\s+(businesses|staff|business_branding)\s+TO\s+[^;]*\banon\b", xp, re.I))
    require("041 revokes PUBLIC/anon on user_xp", bool(re.search(r"REVOKE\s+ALL\s+ON\s+(?:public\.)?user_xp\s+FROM\s+PUBLIC\s*,\s*anon", xp, re.I)))
    require("041 grants user_xp only to authenticated/service roles", "GRANT SELECT, INSERT, UPDATE, DELETE ON user_xp TO authenticated;" in xp and "GRANT ALL ON user_xp TO postgres, service_role;" in xp and not re.search(r"GRANT\\s+ALL\\s+ON\\s+user_xp\\s+TO\\s+[^;]*\\banon\\b", xp, re.I))
    require("041 retains user_xp RLS", bool(re.search(r"ALTER\\s+TABLE\\s+user_xp\\s+ENABLE\\s+ROW\\s+LEVEL\\s+SECURITY", xp, re.I)))
    for policy in ("user_xp_own_select", "user_xp_own_insert", "user_xp_own_update", "user_xp_own_delete"):
        require(f"041 has authenticated own-row policy {policy}", bool(re.search(rf"CREATE\\s+POLICY\\s+{policy}\\s+ON\\s+user_xp\\s+FOR\\s+(?:SELECT|INSERT|UPDATE|DELETE)\\s+TO\\s+authenticated\\b", xp, re.I)) and "user_id = auth.uid()" in xp)

    for policy, table in (
        ("businesses_own_select", "businesses"),
        ("businesses_own_update", "businesses"),
        ("staff_business_select", "staff"),
        ("staff_self_update", "staff"),
        ("staff_admin_manage", "staff"),
        ("branding_business_select", "business_branding"),
        ("branding_business_update", "business_branding"),
        ("branding_business_insert", "business_branding"),
        ("user_xp_own_select", "user_xp"),
        ("user_xp_own_insert", "user_xp"),
        ("user_xp_own_update", "user_xp"),
        ("user_xp_own_delete", "user_xp"),
    ):
        require(f"074 safely replaces {policy}", drop_precedes_create(rls, policy, table))

    for trigger in ("evt_payment_received_insert", "evt_invoice_paid", "evt_deal_won", "evt_inventory_low", "evt_staff_joined", "evt_staff_exited"):
        drops = len(re.findall(rf"DROP\s+TRIGGER\s+IF\s+EXISTS\s+{trigger}\b", triggers, re.I))
        creates = len(re.findall(rf"CREATE\s+TRIGGER\s+{trigger}\b", triggers, re.I))
        require(f"059 replaces every {trigger} trigger", creates > 0 and drops >= creates)

    require("early intelligence_capacity is tenant-bound", all(x in intelligence for x in ("s.business_id = p_business_id", "s.user_id = auth.uid()", "s.active = true")))
    require("early intelligence_capacity has controlled search_path", "SET search_path = public, pg_temp" in intelligence)
    require("early intelligence_capacity revokes PUBLIC/anon", bool(re.search(r"REVOKE\s+ALL\s+ON\s+FUNCTION\s+public\.intelligence_capacity\(uuid\)\s+FROM\s+PUBLIC\s*,\s*anon", intelligence, re.I)))
    require("diagnose_business checks tenant membership", all(x in memory for x in ("s.business_id = p_business_id", "s.user_id = auth.uid()", "s.active = true")))
    require("diagnose_business revokes PUBLIC/anon", bool(re.search(r"REVOKE\s+ALL\s+ON\s+FUNCTION\s+public\.diagnose_business\(UUID\)\s+FROM\s+PUBLIC\s*,\s*anon", memory, re.I)))
    require("is_business_in_trial revokes PUBLIC/anon", bool(re.search(r"REVOKE\s+ALL\s+ON\s+FUNCTION\s+public\.is_business_in_trial\(uuid\)\s+FROM\s+PUBLIC\s*,\s*anon", trials, re.I)))
    require("current_metrics fallback binds active caller to tenant", all(x in fallback for x in ("s.business_id=p_business_id", "s.user_id=auth.uid()", "s.active=true")))
    require("current_metrics fallback revokes PUBLIC/anon", bool(re.search(r"REVOKE\s+ALL\s+ON\s+FUNCTION\s+public\.current_metrics\(UUID\)\s+FROM\s+PUBLIC\s*,\s*anon", fallback, re.I)))

    print("Replay-sensitive first-definition source contracts: PASS")
    print("NOTE: PostgreSQL replay and role-based security probes remain mandatory.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except AssertionError as exc:
        print(f"FAIL {exc}", file=sys.stderr)
        raise SystemExit(1)
