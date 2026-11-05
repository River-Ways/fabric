#!/usr/bin/env python3
"""Remove the two sources of non-convergent SEED content.

Unlike guard_migrations.py (which stops a migration aborting) and
fix_replay_forward_deps.py (which repairs cross-file object redefinition),
this repairs the two ways replay CHANGES ROW CONTENT. Both were invisible to an
exit-code check: the migration succeeded every time while quietly duplicating or
re-timestamping rows.

DEFECT 1 -- silent row duplication. A seed INSERT ends in `ON CONFLICT DO
NOTHING`, but the table has no unique constraint covering the seeded columns, so
the conflict never fires and every replay appends the rows again. The conflict
target must be an actual unique key for the guard to work.

DEFECT 2 -- updated_at churn. A declarative catalog seed uses
`ON CONFLICT ... DO UPDATE SET ..., updated_at = now()`. On a replay that changes
nothing, the row is still rewritten and its timestamp moves, so the content
fingerprint never stabilises. For declarative seed data the timestamp should
reflect when the CONTENT changed; a no-op replay must preserve it. The
assignment is rewritten to a self-reference (the existing value) so a real
change still writes the new content.

Run AFTER guard_migrations.py and fix_replay_forward_deps.py.

Usage: python3 scripts/fix_seed_replay_duplication.py [repo_root]
"""
from __future__ import annotations

import pathlib
import re
import sys

# ---------------------------------------------------------------- DEFECT 1

# exchange_rates is seeded by 038 with `ON CONFLICT DO NOTHING`, but the only
# unique key is the primary key on a generated id, so the conflict can never
# fire and every replay appends the same five rates. Guard the seed with an
# existence check instead of a conflict target: that needs no new constraint and
# cannot reject a legitimate future row.
EXCHANGE_RATES_OLD = """\
-- Seed with common rates
INSERT INTO exchange_rates (base_currency, target_currency, rate, source, effective_from) VALUES
  ('USD', 'NGN', 1550.00, 'manual', CURRENT_DATE),
  ('EUR', 'NGN', 1680.00, 'manual', CURRENT_DATE),
  ('GBP', 'NGN', 1950.00, 'manual', CURRENT_DATE),
  ('USD', 'EUR', 0.92, 'manual', CURRENT_DATE),
  ('USD', 'GBP', 0.79, 'manual', CURRENT_DATE)
ON CONFLICT DO NOTHING;"""

EXCHANGE_RATES_NEW = """\
-- Seed with common rates.
-- Replay safety: the only unique key here is the generated primary key, so the
-- original `ON CONFLICT DO NOTHING` could never fire and every replay appended
-- the same five rates again. An existence check makes the seed idempotent
-- without adding a constraint that could reject a legitimate future rate.
INSERT INTO exchange_rates (base_currency, target_currency, rate, source, effective_from)
SELECT v.base_currency, v.target_currency, v.rate, v.source, v.effective_from
FROM (VALUES
  ('USD', 'NGN', 1550.00, 'manual', CURRENT_DATE),
  ('EUR', 'NGN', 1680.00, 'manual', CURRENT_DATE),
  ('GBP', 'NGN', 1950.00, 'manual', CURRENT_DATE),
  ('USD', 'EUR', 0.92, 'manual', CURRENT_DATE),
  ('USD', 'GBP', 0.79, 'manual', CURRENT_DATE)
) AS v(base_currency, target_currency, rate, source, effective_from)
WHERE NOT EXISTS (
  SELECT 1 FROM exchange_rates e
  WHERE e.base_currency = v.base_currency
    AND e.target_currency = v.target_currency
    AND e.effective_from = v.effective_from
);"""

# sso_providers is seeded by 014 with `ON CONFLICT DO NOTHING` against a table
# whose only unique key is (business_id, provider) -- and 014 sets neither
# column. Same fix: an existence check on the catalog identity. A partial unique
# index is NOT usable here because business_id is added later (053), so the
# column does not exist yet when 014 runs.
SSO_OLD = """\
INSERT INTO sso_providers (name, provider_type, logo_url, color, description) VALUES
  ('Okta', 'oidc', 'https://www.google.com/s2/favicons?domain=okta.com', '#007DC1', 'Enterprise identity management'),
  ('Microsoft', 'oidc', 'https://www.google.com/s2/favicons?domain=microsoft.com', '#0078D4', 'Azure Active Directory / Microsoft 365'),
  ('Google', 'oidc', 'https://www.google.com/s2/favicons?domain=google.com', '#4285F4', 'Google Workspace'),
  ('OneLogin', 'saml', 'https://www.google.com/s2/favicons?domain=onelogin.com', '#2B5B84', 'Enterprise SSO'),
  ('Generic SAML', 'saml', NULL, '#6366F1', 'Custom SAML 2.0 provider'),
  ('Generic OIDC', 'oidc', NULL, '#8B5CF6', 'Custom OpenID Connect provider')
ON CONFLICT DO NOTHING;"""

SSO_NEW = """\
-- Replay safety: the only unique key is (business_id, provider) and this
-- catalog seed sets neither, so the original `ON CONFLICT DO NOTHING` never
-- fired and every replay appended a second copy of all six providers.
INSERT INTO sso_providers (name, provider_type, logo_url, color, description)
SELECT v.name, v.provider_type, v.logo_url, v.color, v.description
FROM (VALUES
  ('Okta', 'oidc', 'https://www.google.com/s2/favicons?domain=okta.com', '#007DC1', 'Enterprise identity management'),
  ('Microsoft', 'oidc', 'https://www.google.com/s2/favicons?domain=microsoft.com', '#0078D4', 'Azure Active Directory / Microsoft 365'),
  ('Google', 'oidc', 'https://www.google.com/s2/favicons?domain=google.com', '#4285F4', 'Google Workspace'),
  ('OneLogin', 'saml', 'https://www.google.com/s2/favicons?domain=onelogin.com', '#2B5B84', 'Enterprise SSO'),
  ('Generic SAML', 'saml', NULL, '#6366F1', 'Custom SAML 2.0 provider'),
  ('Generic OIDC', 'oidc', NULL, '#8B5CF6', 'Custom OpenID Connect provider')
) AS v(name, provider_type, logo_url, color, description)
WHERE NOT EXISTS (
  SELECT 1 FROM sso_providers s
  WHERE s.name = v.name AND s.provider_type = v.provider_type
);"""

# ---------------------------------------------------------------- DEFECT 2

# Three catalog tables are re-stamped on every replay. None of them is a seed
# bug: each has a statement that rewrites an already-correct row, and the table
# carries a generic `BEFORE UPDATE ... updated_at := now()` trigger, so a no-op
# write still moves the timestamp. The fix is to make each statement skip the
# row when nothing would change. Every patch below is a no-op on a first
# application (the row does not exist yet or already has the target value) and
# only affects the replay.

# (relative path, original, replacement)
NOOP_UPSERT_PATCHES = [
    # feature_flags: a data-repair UPDATE that sets the value it already has.
    (
        "supabase/migrations/20260925000004_fix_feature_flag_rollout_schema.sql",
        "update public.feature_flags\nset rollout_percentage=100\nwhere key='automations';",
        "update public.feature_flags\nset rollout_percentage=100\n"
        "-- Replay safety: this repair already holds after the first pass, but the\n"
        "-- table's updated_at trigger fired on every replay and moved the row.\n"
        "where key='automations' and rollout_percentage is distinct from 100;",
    ),
    # platform_alert_thresholds: 20260822125000 deletes the two thresholds that
    # 20260822150000 immediately re-inserts, so each replay recreates them with a
    # new updated_at. Excluding the re-seeded keys from the delete leaves the
    # same final content and makes it stable.
    (
        "supabase/migrations/20260822125000_manual_payment_flow.sql",
        "    delete from public.platform_alert_thresholds\n"
        "    where key ~ '^(paystack|flutterwave|termii|resend|whatsapp|meta)\\.'\n"
        "       or (system in ('payments','notifications') and key not like 'supabase.%');",
        "    -- Replay safety: 20260822150000 re-seeds paystack/resend below with the\n"
        "    -- exact values this delete removes, so each replay deleted and recreated\n"
        "    -- them with a new updated_at. Keep the keys that are about to be\n"
        "    -- re-seeded; the final content is unchanged and now stable.\n"
        "    delete from public.platform_alert_thresholds\n"
        "    where key not in ('paystack.consecutive_failures','resend.consecutive_failures')\n"
        "      and (key ~ '^(paystack|flutterwave|termii|resend|whatsapp|meta)\\.'\n"
        "       or (system in ('payments','notifications') and key not like 'supabase.%'));",
    ),
    (
        "supabase/migrations/20260101000013_automation_health_and_scheduled.sql",
        "UPDATE module_status\n"
        "SET notes = 'Real execution engine (007: execute_automation_action for deal/invoice/task/staff triggers) + scheduled-automations executor (20260101000013: run_due_automations, hourly pg_cron) + automation_health RPC. Ready where the migration is applied.'\n"
        "WHERE module_key = 'automations';",
        "UPDATE module_status\n"
        "SET notes = 'Real execution engine (007: execute_automation_action for deal/invoice/task/staff triggers) + scheduled-automations executor (20260101000013: run_due_automations, hourly pg_cron) + automation_health RPC. Ready where the migration is applied.'\n"
        "WHERE module_key = 'automations'\n"
        "  AND notes IS DISTINCT FROM 'Real execution engine (007: execute_automation_action for deal/invoice/task/staff triggers) + scheduled-automations executor (20260101000013: run_due_automations, hourly pg_cron) + automation_health RPC. Ready where the migration is applied.';",
    ),
    # module_status catalog upsert: the seed must not re-assert its historical
    # notes on every replay. 20260101000013 later corrects the `automations`
    # note, so a guarded UPDATE here would still overwrite the corrected value
    # and then be corrected again -- a content oscillation that moves
    # updated_at twice per pass. A seed establishes the catalog; corrections come
    # from later migrations, so the replay must not touch an existing row.
    (
        "supabase/migrations/20260101000005_two_flag_module_gate.sql",
        "ON CONFLICT (module_key) DO UPDATE SET ready = EXCLUDED.ready, notes = EXCLUDED.notes;",
        "-- Replay safety: the catalog seed only establishes rows. Later migrations\n"
        "-- correct individual notes, so re-asserting the seeded values on every\n"
        "-- replay would fight them and move updated_at twice per pass.\n"
        "ON CONFLICT (module_key) DO NOTHING;",
    ),
]

# The contract seed is a generated artifact: one `insert ... on conflict(rule_key)
# do update ...` per contract object. Each one rewrote the row (and moved
# updated_at) on every replay even when the contract was unchanged. Guarded here
# rather than only in the generator so an already-committed seed is also repaired.
INTEGRITY_RULES_OLD = (
    " on conflict(rule_key) do update set contract = excluded.contract,"
    " contract_status = 'registered', updated_at = now();"
)
INTEGRITY_RULES_NEW = (
    " on conflict(rule_key) do update set contract = excluded.contract,"
    " contract_status = 'registered', updated_at = now()"
    " where (integrity_rules.contract, integrity_rules.contract_status)"
    " is distinct from (excluded.contract, 'registered');"
)


# ---------------------------------------------------------------- DEFECT 3

# A declarative catalog seed ends in `ON CONFLICT ... DO UPDATE SET ...`. The
# table usually carries a generic `BEFORE UPDATE ... updated_at := now()` trigger,
# so a replay that changes no content still rewrites the row and moves the
# timestamp -- the fingerprint never stabilises. Rewriting the assignment to a
# self-reference does NOT help: the trigger overwrites it. The only reliable fix
# is to make the upsert skip the row entirely when nothing would change, by
# adding a `WHERE` that compares every non-timestamp assignment against the
# stored row. A real change still updates; a content-identical replay is a no-op.
#
# Scoped to plain `INSERT ... VALUES ... ON CONFLICT ... DO UPDATE`. Statements
# that read from a subquery/CTE are skipped because there `EXCLUDED` is not the
# only reference and the guard shape differs.

INSERT_HEAD_RE = re.compile(
    r"insert\s+into\s+(?P<tbl>(?!storage\.)(?:public\.)?[\w\"]+)", re.IGNORECASE
)
DO_UPDATE_SET_RE = re.compile(r"do\s+update\s+set\b", re.IGNORECASE)
TIMESTAMP_COLS = {"updated_at", "created_at"}

# Only declarative catalog seeds are transformed. Restricting to a known set of
# tables keeps the change reviewable and avoids touching transactional upserts,
# whose statements often sit inside plpgsql bodies where a trailing WHERE would
# be a syntax error.
SEED_TABLES = {
    "email_templates",
    "integrity_rules",
    "metric_definitions",
    "module_status",
    "module_plan_tiers",
    "notification_templates",
    "feature_flags",
    "platform_feature_catalog",
    "pricing_tiers",
    "currency_catalog",
    "commercial_products",
    "commercial_prices",
    "marketplace_fee_schedules",
    "avenize_country_rules",
    "avenize_feature_contracts",
    "platform_alert_thresholds",
    "health_metric_map",
}


def _split_assignments(set_list: str) -> list[tuple[str, str]]:
    """Split a SET list into (column, expression) at top-level commas."""
    parts, depth, cur = [], 0, []
    i, n = 0, len(set_list)
    while i < n:
        c = set_list[i]
        if c == "'":
            j = i + 1
            while j < n and not (set_list[j] == "'" and set_list[j - 1] != "\\"):
                j += 1
            cur.append(set_list[i:j + 1])
            i = j + 1
            continue
        if c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        elif c == "," and depth == 0:
            parts.append("".join(cur))
            cur = []
            i += 1
            continue
        cur.append(c)
        i += 1
    if cur:
        parts.append("".join(cur))
    out = []
    for p in parts:
        if "=" in p:
            col, expr = p.split("=", 1)
            out.append((col.strip().strip('"'), expr.strip()))
    return out


def guard_noop_upserts(text: str) -> tuple[str, int]:
    """Anchor on each DO UPDATE and take the nearest preceding INSERT as its own.

    Parsing forward from an INSERT is unreliable: seed VALUES contain semicolons
    inside HTML strings, so a forward scan can run past the statement it belongs
    to and attach the guard to the wrong upsert. Anchoring on `do update set` and
    walking backwards to the closest `insert into` cannot cross another INSERT,
    because the closest one is by definition the statement being updated.
    """
    edits = []
    for du in DO_UPDATE_SET_RE.finditer(text):
        heads = list(INSERT_HEAD_RE.finditer(text, 0, du.start()))
        if not heads:
            continue
        head = heads[-1]
        tbl = head.group("tbl").replace("public.", "").strip('"')
        if tbl not in SEED_TABLES:
            continue
        if re.search(r"\bselect\b", text[head.end():du.start()], re.IGNORECASE):
            continue  # INSERT ... SELECT: EXCLUDED is not the only source
        end = text.find(";", du.end())
        if end < 0:
            continue
        set_list = text[du.end():end]
        if re.search(r"\bwhere\b", set_list, re.IGNORECASE):
            continue  # already guarded
        content = [
            (c, e)
            for c, e in _split_assignments(set_list)
            if c.lower() not in TIMESTAMP_COLS
        ]
        if not content:
            continue
        predicate = "not (" + " and ".join(
            f"{tbl}.{c} is not distinct from ({e})" for c, e in content
        ) + ")"
        edits.append((end, f"\nwhere {predicate}"))
    if not edits:
        return text, 0
    out = text
    for pos, ins in sorted(edits, key=lambda e: e[0], reverse=True):
        out = out[:pos] + ins + out[pos:]
    return out, len(edits)


def patch(root: pathlib.Path, rel: str, edits: list[tuple[str, str]]) -> int:
    path = root / rel
    if not path.exists():
        print(f"SKIP (absent) {rel}")
        return 0
    text = path.read_text()
    applied = 0
    for old, new in edits:
        if new in text:
            continue
        if old not in text:
            print(f"WARN pattern not found in {rel}")
            continue
        text = text.replace(old, new, 1)
        applied += 1
    path.write_text(text)
    if applied:
        print(f"applied {applied} edit(s) to {rel}")
    return applied


def main() -> int:
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    total = 0

    # DEFECT 1a: exchange_rates seed becomes idempotent.
    total += patch(
        root,
        "supabase/migrations/038_critical_infrastructure.sql",
        [(EXCHANGE_RATES_OLD, EXCHANGE_RATES_NEW)],
    )

    # DEFECT 1b: sso_providers catalog seed becomes idempotent.
    total += patch(
        root,
        "supabase/migrations/014_sso_auth.sql",
        [(SSO_OLD, SSO_NEW)],
    )

    # DEFECT 2: stop the three catalog tables being re-stamped on replay.
    for rel, old, new in NOOP_UPSERT_PATCHES:
        total += patch(root, rel, [(old, new)])

    # DEFECT 2b: the generated contract seed rewrote every integrity_rules row
    # (and moved updated_at) on each replay.
    seed = "supabase/migrations/20260822160000_contract_integrity_seed.sql"
    seed_path = root / seed
    if seed_path.exists():
        text = seed_path.read_text()
        n = text.count(INTEGRITY_RULES_OLD)
        if n:
            seed_path.write_text(text.replace(INTEGRITY_RULES_OLD, INTEGRITY_RULES_NEW))
            print(f"guarded {n} integrity_rules upsert(s) in {seed}")
            total += n

    # DEFECT 3: a content-identical upsert must not rewrite the row.
    changed = 0
    for path in sorted((root / "supabase/migrations").glob("*.sql")):
        text = path.read_text()
        if "do update" not in text.lower():
            continue
        new_text, k = guard_noop_upserts(text)
        if k:
            path.write_text(new_text)
            changed += k
            print(f"guarded {k} no-op upsert(s) in {path.name}")
    total += changed

    print(f"seed replay repairs applied: {total}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
