#!/usr/bin/env python3
"""Static guard for early migration definitions that must be safe before later closures run."""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"

def read(name: str) -> str:
    path = MIGRATIONS / name
    if not path.is_file():
        raise RuntimeError(f"required migration is missing: {name}")
    return path.read_text(encoding="utf-8")

def section(source: str, start: str, end: str) -> str:
    a = source.find(start)
    if a < 0:
        raise RuntimeError(f"missing source anchor: {start}")
    b = source.find(end, a)
    if b < 0:
        raise RuntimeError(f"missing end anchor after: {start}")
    return source[a:b + len(end)]

checks: list[tuple[bool, str]] = []

def check(condition: bool, label: str) -> None:
    checks.append((condition, label))

def uncomment(source: str) -> str:
    source = re.sub(r"/\*.*?\*/", "", source, flags=re.S)
    return re.sub(r"(?m)^\s*--.*$", "", source)

try:
    user_xp = uncomment(read("041_business_insert_policy.sql"))
    check(bool(re.search(r"ALTER\s+TABLE\s+(?:public\.)?user_xp\s+ENABLE\s+ROW\s+LEVEL\s+SECURITY", user_xp, re.I)),
          "041 keeps RLS enabled on user_xp")
    check(not bool(re.search(r"ALTER\s+TABLE\s+(?:public\.)?user_xp\s+DISABLE\s+ROW\s+LEVEL\s+SECURITY", user_xp, re.I)),
          "041 never disables user_xp RLS")
    check(not bool(re.search(r"GRANT\s+ALL\s+ON\s+(?:TABLE\s+)?(?:public\.)?user_xp\s+TO\s+[^;]*\banon\b", user_xp, re.I)),
          "041 never grants user_xp to anon")
    check(not bool(re.search(r"CREATE\s+POLICY[^;]*ON\s+(?:public\.)?user_xp\s+FOR\s+ALL[^;]*USING\s*\(\s*true\s*\)", user_xp, re.I | re.S)),
          "041 has no world-open user_xp policy")
    for name, command, predicate in [
        ("user_xp_own_select", "SELECT", "USING"),
        ("user_xp_own_insert", "INSERT", "WITH CHECK"),
        ("user_xp_own_update", "UPDATE", "USING"),
        ("user_xp_own_delete", "DELETE", "USING"),
    ]:
        pattern = rf"CREATE\s+POLICY\s+{name}\s+ON\s+(?:public\.)?user_xp\s+FOR\s+{command}\s+TO\s+authenticated"
        check(bool(re.search(pattern, user_xp, re.I)), f"041 defines authenticated-only {name}")
        check("user_id = auth.uid()" in user_xp.lower(), "041 binds user_xp policies to auth.uid()")

    for table in ("businesses", "staff", "business_branding"):
        check(bool(re.search(rf"ALTER\s+TABLE\s+(?:public\.)?{table}\s+ENABLE\s+ROW\s+LEVEL\s+SECURITY", user_xp, re.I)),
              f"041 keeps RLS enabled on {table}")
        check(not bool(re.search(rf"ALTER\s+TABLE\s+(?:public\.)?{table}\s+DISABLE\s+ROW\s+LEVEL\s+SECURITY", user_xp, re.I)),
              f"041 never disables {table} RLS")
        check(not bool(re.search(rf"GRANT\s+ALL\s+ON\s+(?:TABLE\s+)?(?:public\.)?{table}\s+TO\s+[^;]*\banon\b", user_xp, re.I)),
              f"041 never grants {table} to anon")
        check(not bool(re.search(rf"CREATE\s+POLICY[^;]*ON\s+(?:public\.)?{table}\s+FOR\s+ALL[^;]*USING\s*\(\s*true\s*\)", user_xp, re.I | re.S)),
              f"041 has no world-open {table} policy")
    check("REVOKE ALL ON TABLE businesses, staff, business_branding, user_xp FROM PUBLIC, anon;" in user_xp,
          "041 revokes PUBLIC and anon access to all tenant core tables")

    intelligence = read("20260101000006_applied_intelligence.sql")
    ic = section(intelligence, "CREATE OR REPLACE FUNCTION intelligence_capacity(p_business_id UUID)", "$ic$;")
    ic_lower = ic.lower()
    check("set search_path = public, pg_temp" in ic_lower, "earliest intelligence_capacity has controlled search_path")
    check("from public.staff s" in ic_lower and "left join public.tasks t" in ic_lower and "left join public.tickets tk" in ic_lower,
          "earliest intelligence_capacity schema-qualifies tenant tables")
    check("s.user_id = auth.uid()" in ic_lower and "s.active = true" in ic_lower and "s.business_id = p_business_id" in ic_lower,
          "earliest intelligence_capacity is scoped to the active caller membership")
    check("REVOKE ALL ON FUNCTION public.intelligence_capacity(uuid) FROM PUBLIC, anon;" in intelligence,
          "earliest intelligence_capacity revokes PUBLIC and anon")
    check("GRANT EXECUTE ON FUNCTION public.intelligence_capacity(uuid) TO authenticated;" in intelligence,
          "earliest intelligence_capacity preserves authenticated product access")

    diagnosis = read("20260818230000_business_memory_recall.sql")
    diagnose_fn = section(diagnosis, "CREATE OR REPLACE FUNCTION public.diagnose_business(p_business_id UUID)", "$$;")
    diagnose_lower = diagnose_fn.lower()
    check("s.business_id = p_business_id" in diagnose_lower and "s.user_id = auth.uid()" in diagnose_lower and "s.active = true" in diagnose_lower,
          "diagnose_business checks active tenant membership before metrics")
    check("REVOKE ALL ON FUNCTION public.diagnose_business(UUID) FROM PUBLIC, anon;" in diagnosis,
          "diagnose_business revokes PUBLIC and anon")

    trial = read("20260902140000_enforce_individual_seven_day_trials_and_feature_gate.sql")
    check("REVOKE ALL ON FUNCTION public.is_business_in_trial(uuid) FROM PUBLIC, anon;" in trial,
          "trial RPC revokes PUBLIC and anon")

    drift = read("zz_live_console_drift_reconciliation.sql")
    current_metrics = section(drift, "IF to_regprocedure('public.current_metrics(uuid)') IS NULL THEN", "END $$;").lower()
    check("s.user_id=auth.uid()" in current_metrics and "s.business_id=p_business_id" in current_metrics,
          "fallback current_metrics requires caller membership")
    check("revoke all on function public.current_metrics(uuid) from public, anon;" in current_metrics,
          "fallback current_metrics revokes PUBLIC and anon")

    quota = read("20261117210000_sarah_atomic_daily_quota.sql")
    quota_fn = section(quota, "CREATE OR REPLACE FUNCTION public.consume_sarah_daily_quota(", "GRANT EXECUTE ON FUNCTION public.consume_sarah_daily_quota(uuid, integer) TO authenticated, service_role;").lower()
    check(bool(re.search(
        r"v_caller_role\\s*=\\s*'authenticated'\\s+AND\\s+p_limit\\s*<>\\s*100",
        quota_fn,
        re.I,
    )), "earliest Sarah quota migration fixes authenticated callers to 100")
    check(bool(re.search(
        r"v_caller_role\\s+NOT\\s+IN\\s*\\(\\s*'authenticated'\\s*,\\s*'service_role'\\s*\\)",
        quota_fn,
        re.I,
    )), "earliest Sarah quota migration rejects untrusted roles")
    check("get_current_accessible_businesses()" in quota_fn,
          "earliest Sarah quota migration checks accessible business membership")
    check("revoke all on function public.consume_sarah_daily_quota(uuid, integer) from public, anon;" in quota.lower(),
          "earliest Sarah quota migration revokes PUBLIC and anon")

    seed = read("zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_seed_ai_roles_admin_guard.sql").lower()
    check("public.has_business_role(p_business_id, array['owner','admin'])" in seed,
          "AI role seeding requires business owner/admin")
    check("set search_path = public, auth, pg_temp" in seed,
          "AI role seeding has controlled search_path")
    check("revoke all on function public.seed_ai_roles(uuid) from public, anon;" in seed,
          "AI role seeding revokes PUBLIC and anon")

    # Replaying a migration must drop every object it creates before recreating it.
    # This specifically protects the observed 074 failure where businesses_own_select
    # already existed, aborting the migration before its user_xp lockdown ran.
    def check_replay_guarded_creations(filename: str, object_kind: str, expected_count: int) -> None:
        source = uncomment(read(filename))
        if object_kind == "trigger":
            drop_pattern = re.compile(
                r"DROP\s+TRIGGER\s+IF\s+EXISTS\s+([A-Za-z_][A-Za-z0-9_]*)\s+ON\s+([A-Za-z_][A-Za-z0-9_]*)\s*;",
                re.I,
            )
            create_pattern = re.compile(
                r"CREATE\s+TRIGGER\s+([A-Za-z_][A-Za-z0-9_]*)\b[^;]*?\bON\s+([A-Za-z_][A-Za-z0-9_]*)\b",
                re.I | re.S,
            )
        elif object_kind == "policy":
            drop_pattern = re.compile(
                r'DROP\s+POLICY\s+IF\s+EXISTS\s+"([^"]+)"\s+ON\s+([A-Za-z_][A-Za-z0-9_]*)\s*;',
                re.I,
            )
            create_pattern = re.compile(
                r'CREATE\s+POLICY\s+"([^"]+)"\s+ON\s+([A-Za-z_][A-Za-z0-9_]*)\b',
                re.I | re.S,
            )
        else:
            raise ValueError(f"unsupported replay-guard object kind: {object_kind}")

        drops = list(drop_pattern.finditer(source))
        creates = list(create_pattern.finditer(source))
        check(
            len(creates) == expected_count,
            f"{filename} retains exactly {expected_count} expected CREATE {object_kind.upper()} statements",
        )

        last_create: dict[tuple[str, str], int] = {}
        for created in creates:
            key = (created.group(1).lower(), created.group(2).lower())
            previous_create = last_create.get(key, -1)
            guarded = any(
                (dropped.group(1).lower(), dropped.group(2).lower()) == key
                and previous_create < dropped.start() < created.start()
                for dropped in drops
            )
            check(
                guarded,
                f"{filename} drops {object_kind} {key[0]} on {key[1]} before recreation",
            )
            last_create[key] = created.start()

    check_replay_guarded_creations("059_event_emitter_triggers.sql", "trigger", 7)
    check_replay_guarded_creations("074_critical_rls_fix.sql", "policy", 12)
except Exception as exc:
    print(f"FAIL: {exc}", file=sys.stderr)
    raise SystemExit(1)

for passed, label in checks:
    print(f"{'PASS' if passed else 'FAIL'}: {label}")

failed = [label for passed, label in checks if not passed]
print(f"Replay source-safety checks: {len(checks) - len(failed)} PASS, {len(failed)} FAIL.")
raise SystemExit(1 if failed else 0)
