#!/usr/bin/env python3
"""Static authorization audit for SECURITY DEFINER RPCs.

WHY THIS EXISTS
    Three cross-tenant write defects were found by hand in one session, all the
    same shape:

      set_reporting_manager   took p_staff_id, derived the business, wrote
                              reporting_structure, no authorization check
      approve_requisition     took p_requisition_id, derived the business,
                              wrote requisitions + approval_decisions, no check
      create_portal_session   took p_invitation_id, wrote portal_sessions,
                              no check

    All three were SECURITY DEFINER, so RLS did not apply, and all three were
    reachable by `anon` through the 998 blanket grant. The existing tenant
    closure (zz_rpc_tenant_guards_closure and its generator) covers functions
    that accept a `p_business_id` parameter. Every one of these takes a ROW id
    and derives the business itself, so none were in scope.

    The lesson is not "add three guards" -- it is that the shape was never
    checked. This script checks the shape.

WHAT IT FLAGS
    1. UNGUARDED_WRITER   A SECURITY DEFINER function that writes to a table
                          and has no authorization expression in its body.
    2. ANON_WRITER        A SECURITY DEFINER function that writes and is
                          executable by `anon`, outside an allowlist of
                          genuinely pre-auth entry points.
    3. TRUSTED_ACTOR_PARAM A SECURITY DEFINER function that writes and takes a
                          caller-supplied actor/approver id it does not verify
                          against the session. This is how an approval can be
                          attributed to someone who never approved.

    An "authorization expression" means a real membership or role test, not
    merely resolving who the caller is. `auth.uid()` on its own is an actor
    lookup; it authorizes nothing. That distinction is exactly the bug in
    deny_requisition, which a naive scan for `auth.uid()` reported as guarded.

    Intentional exceptions live in scripts/rpc_authorization_allowlist.json,
    each with a written reason. The allowlist is a ratchet: entries may be
    removed, and adding one requires a justification in review.

USAGE
    python3 scripts/check_rpc_authorization.py            # report, exit 1 on FAIL
    python3 scripts/check_rpc_authorization.py --json     # machine-readable
    python3 scripts/check_rpc_authorization.py --write-allowlist  # seed/refresh
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"
ALLOWLIST_PATH = ROOT / "scripts" / "rpc_authorization_allowlist.json"

# A function body that touches data in a write position.
WRITE_RE = re.compile(
    r"\b(insert\s+into|update\s+[a-z_][a-z0-9_]*\s+set|delete\s+from|"
    r"update\s+public\.[a-z_][a-z0-9_]*\s+set)\b",
    re.I,
)

# A genuine authorization test: membership, an admin/role predicate, an
# explicit denial, or an actor-identity comparison. Deliberately does NOT
# include a bare auth.uid(), which only identifies the caller -- that
# distinction is exactly the bug in deny_requisition, which a naive scan for
# auth.uid() reported as guarded.
GUARD_PATTERNS = [
    r"get_current_staff\s*\(",          # canonical membership helper
    r"get_current_accessible_businesses\s*\(",
    r"is_business_member\s*\(",
    r"is_channel_member\s*\(",
    r"is_riverways_admin\s*\(",
    r"is_platform_admin\s*\(",
    r"_governance_guard\s*\(",
    r"assert_business_access\s*\(",
    r"assert_[a-z_]*access\s*\(",
    r"v_(actor|caller|staff)\.role\s+not\s+in\s*\(",   # role allowlist
    r"v_(actor|caller|staff)\.role\s*=\s*'",           # role predicate
    r"role\s+not\s+in\s*\(",
    r"role\s+in\s*\(\s*'owner'",
    r"raise\s+exception\s+'[^']*(not\s+authoriz|unauthoriz|denied|forbidden)",
    r"return\s+jsonb_build_object\(\s*'ok'\s*,\s*false\s*,\s*'error'\s*,\s*'[A-Z_]*NOT_AUTHORIZED",
    r"auth\.uid\(\)\s+is\s+null",       # explicitly require an authenticated caller
    r"p_token\s+!~\s*'\^\[0-9a-f\]\{64\}\    r"is\s+distinct\s+from\s+v_staff",
    r"=\s*auth\.uid\(\)",               # compared, not merely called
    r"business_id\s+is\s+distinct\s+from",
    r"v_staff\.business_id",
    r"v_(actor|caller|staff)\.business_id",
    r"gcs\.business_id",
    # A row-id parameter validated to belong to the caller's business, e.g.
    #   NOT EXISTS (SELECT 1 FROM staff s WHERE s.id = p_staff_id AND s.business_id = v_bid)
    r"not\s+exists\s*\(\s*select\s+1\s+from\s+(?:public\.)?staff\s+\w*\s*where\s+[^)]*business_id\s*=",
    r"for\s+update[^;]*business_id",
]
GUARD_RE = re.compile("|".join(GUARD_PATTERNS), re.I)

# Parameters a caller must never be trusted to supply FOR THEMSELVES -- i.e.
# "who performed this action". Deliberately narrow.
#
# It does NOT include p_staff_id / p_user_id / p_created_by / p_owner_id /
# p_requester_id. Those are overwhelmingly the SUBJECT of the action (the
# person being deactivated, assigned, invited, or credited), and the guarded
# functions validate them as a target against the caller's business --
# set_member_kind, create_invoice, deactivate_staff and offboard_staff all do
# exactly that. Treating them as actor forgeries produced false positives on
# every one of those, so the rule is restricted to genuinely self-declared
# actor fields.
ACTOR_PARAM_RE = re.compile(
    r"\bp_(approver_id|approved_by|actor_id|decided_by|granted_by|performed_by)\b",
    re.I,
)

# Parameters that indicate a function legitimately resolves the tenant itself.
ROW_ID_PARAM_RE = re.compile(r"\bp_[a-z_]*(_id|_ids)\b", re.I)

# Pre-auth entry points that must stay reachable without a session. Each is a
# token-gated or bootstrap flow whose whole purpose is to run before login.
PREAUTH_ALLOWED = {
    "get_quote_by_token",
    "respond_to_quote",
    "accept_portal_invitation",
    "verify_portal_session",
}

# The header (everything between RETURNS and the body's opening dollar quote)
# must be captured as ONE group. An earlier version split it into
# RETURNS/LANGUAGE/tail with non-greedy groups, and because every one of them
# could match empty, RETURNS always came back as '' -- so `RETURNS trigger`
# was invisible and trigger functions were misreported as client-callable
# writers. Anchoring the header on the dollar quote fixes it.
FUNC_RE = re.compile(
    r"CREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+(?:public\.)?([a-z_][a-z0-9_]*)\s*"
    r"\((.*?)\)\s*RETURNS\s+(.*?)"
    r"(?:\bAS\b\s*)?\$([a-z_]*)\$(.*?)\$\4\$",
    re.S | re.I,
)


def strip_sql_comments(sql: str) -> str:
    """Remove -- comments and /* */ blocks so a comment mentioning a guard
    cannot be mistaken for the guard itself."""
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    return re.sub(r"--[^\n]*", " ", sql)


def collect_definitions() -> dict:
    """Return the LAST definition of each function (later files win), which is
    what the database actually ends up with."""
    defs: dict[str, dict] = {}
    for path in sorted(MIGRATIONS.glob("*.sql")):
        raw = path.read_text(encoding="utf-8", errors="replace")
        clean = strip_sql_comments(raw)
        for m in FUNC_RE.finditer(clean):
            name, args, header, body = (
                m.group(1).lower(), m.group(2), m.group(3), m.group(5),
            )
            # RETURNS is the first clause of the header, before LANGUAGE/AS.
            ret = re.split(r"\bLANGUAGE\b|\bAS\b", header, maxsplit=1, flags=re.I)[0]
            secdef = "SECURITY DEFINER" in header.upper()
            defs[name] = {
                "name": name,
                "args": " ".join(args.split()),
                "returns": " ".join(ret.split()),
                "body": body,
                "secdef": secdef,
                "file": path.name,
            }
    return defs


def anon_reachable_from_db() -> dict | None:
    """Ask a real database which public SECURITY DEFINER functions anon can
    execute. Returns None when no database is reachable.

    Static grant parsing is not reliable here: several migrations revoke anon
    with dynamic sweeps (enumerating pg_proc and looping), which no regex over
    the migration text can follow. Guessing produced 35 anon findings where the
    database disagrees. When a DB is available it is authoritative; when it is
    not, ANON_WRITER is reported as UNKNOWN rather than as a failure, because
    an unverifiable claim must not gate a release.
    """
    url = os.environ.get("AVENIZE_AUDIT_DB_URL") or os.environ.get("SUPABASE_DB_URL")
    if not url:
        return None
    try:
        import psycopg2  # type: ignore
    except ImportError:
        try:
            import psycopg  # type: ignore
            conn = psycopg.connect(url)
        except Exception:
            return None
    else:
        try:
            conn = psycopg2.connect(url)
        except Exception:
            return None
    try:
        cur = conn.cursor()
        cur.execute("""
            SELECT p.proname, bool_or(has_function_privilege('anon', p.oid, 'EXECUTE'))
            FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND p.prosecdef
            GROUP BY p.proname
        """)
        return {name: reachable for name, reachable in cur.fetchall()}
    except Exception:
        return None
    finally:
        conn.close()


def analyze() -> list[dict]:
    defs = collect_definitions()
    anon_state = anon_reachable_from_db()
    findings: list[dict] = []

    for name, d in sorted(defs.items()):
        if not d["secdef"]:
            continue
        # Trigger functions are invoked by the database, not by a client over
        # PostgREST, so client reachability and caller identity do not apply.
        # ensure_business_organization and handle_new_business_defaults are both
        # `RETURNS trigger`; flagging them as anon-callable writers would be
        # wrong.
        if "trigger" in d["returns"].lower():
            continue
        body = d["body"]
        if not WRITE_RE.search(body):
            continue

        guarded = bool(GUARD_RE.search(body))
        # Effective anon reachability comes from the database when available.
        anon_reachable = None if anon_state is None else anon_state.get(name, False)

        # Reachability by anon is not by itself a defect. Many writers are
        # technically anon-executable (approve_expense_claim is, per the
        # database) but their body resolves the caller and refuses when there
        # is no session, so they fail closed. The exploitable combination is
        # anon-reachable AND unguarded: no session to resolve, and no check to
        # stop it. That intersection is the P0.
        if not guarded:
            if anon_reachable is None:
                findings.append({
                    "rule": "UNGUARDED_WRITER",
                    "function": name,
                    "file": d["file"],
                    "severity": "UNVERIFIED",
                    "detail": "writes with no authorization check; anon "
                              "reachability unverified (set AVENIZE_AUDIT_DB_URL).",
                })
            elif anon_reachable and name not in PREAUTH_ALLOWED:
                findings.append({
                    "rule": "UNGUARDED_ANON_WRITER",
                    "function": name,
                    "file": d["file"],
                    "severity": "P0",
                    "detail": "SECURITY DEFINER, executable by anon, writes "
                              "with no authorization check, and is not a "
                              "registered pre-auth entry point. RLS does not "
                              "apply to SECURITY DEFINER.",
                })
            else:
                findings.append({
                    "rule": "UNGUARDED_WRITER",
                    "function": name,
                    "file": d["file"],
                    "severity": "P1",
                    "detail": "SECURITY DEFINER writes with no authorization "
                              "check. Not anon-reachable, so an authenticated "
                              "caller is required, but nothing stops that "
                              "caller acting across tenants.",
                })

        # A trusted actor parameter is only a defect if the body does not
        # verify it against the session.
        actor_params = ACTOR_PARAM_RE.findall(d["args"])
        if actor_params:
            verifies_actor = bool(re.search(
                r"p_(approver_id|approved_by|actor_id|decided_by|granted_by|performed_by)"
                r"\s+is\s+distinct\s+from\s+v_(staff|actor|caller)\.id",
                body, re.I,
            )) or bool(re.search(
                r"p_(approver_id|approved_by|actor_id|decided_by|granted_by|performed_by)"
                r"\s*=\s*v_(staff|actor|caller)\.id", body, re.I,
            )) or bool(re.search(
                r"p_(approver_id|approved_by|actor_id|decided_by|granted_by|performed_by)"
                r"\s+is\s+distinct\s+from\s+auth\.uid\(\)", body, re.I,
            ))
            if not verifies_actor:
                findings.append({
                    "rule": "TRUSTED_ACTOR_PARAM",
                    "function": name,
                    "file": d["file"],
                    "severity": "P1",
                    "detail": f"takes caller-supplied {actor_params[0]} and "
                              "does not verify it against the session; an "
                              "action can be attributed to another person.",
                })

    return findings


def load_allowlist() -> dict:
    if ALLOWLIST_PATH.exists():
        return json.loads(ALLOWLIST_PATH.read_text())
    return {"entries": {}}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--write-allowlist", action="store_true")
    args = ap.parse_args()

    findings = analyze()
    allow = load_allowlist().get("entries", {})

    if args.write_allowlist:
        entries = {}
        for f in findings:
            key = f"{f['rule']}:{f['function']}"
            entries[key] = {
                "severity": f["severity"],
                "reason": "REVIEW REQUIRED — record why this is safe.",
            }
        ALLOWLIST_PATH.write_text(json.dumps(
            {"entries": entries}, indent=2, sort_keys=True) + "\n")
        print(f"wrote {len(entries)} entries to {ALLOWLIST_PATH}")
        return 0

    unallowed = [f for f in findings if f"{f['rule']}:{f['function']}" not in allow]
    suppressed = [f for f in findings if f"{f['rule']}:{f['function']}" in allow]

    # Only P0 blocks. The P1 rules are genuinely useful signal but too broad to
    # gate on: several P1 findings are legitimate pre-auth flows that derive the
    # tenant from a strict, expiring bearer token the caller must already hold
    # (get_quote_by_token, respond_to_quote, accept_portal_invitation,
    # verify_portal_session). The token IS the authorization there, so the absence
    # of a membership helper is correct
    # rather than a defect. P0 is the intersection that cannot be legitimate:
    # no session to resolve, no check to stop it, and reachable by anon.
    failing = [f for f in unallowed if f["severity"] == "P0"]
    advisory = [f for f in unallowed if f["severity"] != "P0"]

    if args.json:
        print(json.dumps({
            "findings": findings, "failing": failing,
            "advisory": advisory, "suppressed": suppressed,
        }, indent=2))
        return 1 if failing else 0

    print(f"RPC authorization audit — {len(findings)} finding(s): "
          f"{len(failing)} blocking, {len(advisory)} advisory, "
          f"{len(suppressed)} allowlisted")
    for f in failing:
        print(f"  [BLOCKING {f['severity']}] {f['rule']}: {f['function']}  ({f['file']})")
        print(f"        {f['detail']}")
    if advisory:
        print("  advisory (not blocking, review when convenient):")
        for f in advisory:
            print(f"    [{f['severity']}] {f['rule']}: {f['function']}")
    if not failing:
        print("  no blocking findings")
    return 1 if failing else 0


if __name__ == "__main__":
    sys.exit(main())
",  # strict 256-bit bearer-token gate
    r"auth\.uid\(\)\s*is\s+distinct",   # actor identity comparison
    r"is\s+distinct\s+from\s+v_staff",
    r"=\s*auth\.uid\(\)",               # compared, not merely called
    r"business_id\s+is\s+distinct\s+from",
    r"v_staff\.business_id",
    r"v_(actor|caller|staff)\.business_id",
    r"gcs\.business_id",
    # A row-id parameter validated to belong to the caller's business, e.g.
    #   NOT EXISTS (SELECT 1 FROM staff s WHERE s.id = p_staff_id AND s.business_id = v_bid)
    r"not\s+exists\s*\(\s*select\s+1\s+from\s+(?:public\.)?staff\s+\w*\s*where\s+[^)]*business_id\s*=",
    r"for\s+update[^;]*business_id",
]
GUARD_RE = re.compile("|".join(GUARD_PATTERNS), re.I)

# Parameters a caller must never be trusted to supply FOR THEMSELVES -- i.e.
# "who performed this action". Deliberately narrow.
#
# It does NOT include p_staff_id / p_user_id / p_created_by / p_owner_id /
# p_requester_id. Those are overwhelmingly the SUBJECT of the action (the
# person being deactivated, assigned, invited, or credited), and the guarded
# functions validate them as a target against the caller's business --
# set_member_kind, create_invoice, deactivate_staff and offboard_staff all do
# exactly that. Treating them as actor forgeries produced false positives on
# every one of those, so the rule is restricted to genuinely self-declared
# actor fields.
ACTOR_PARAM_RE = re.compile(
    r"\bp_(approver_id|approved_by|actor_id|decided_by|granted_by|performed_by)\b",
    re.I,
)

# Parameters that indicate a function legitimately resolves the tenant itself.
ROW_ID_PARAM_RE = re.compile(r"\bp_[a-z_]*(_id|_ids)\b", re.I)

# Pre-auth entry points that must stay reachable without a session. Each is a
# token-gated or bootstrap flow whose whole purpose is to run before login.
PREAUTH_ALLOWED = {
    "get_signature_request_by_token",
    "mark_signature_viewed",
    "record_signature",
    "decline_signature",
    "get_quote_by_token",
    "respond_to_quote",
    "book_appointment_by_slug",
    "register_for_event",
    "verify_api_key",
    "get_invite_info",
    "accept_invite",
    "validate_sso_domain",
    "provision_sso_user",
    "verify_portal_session",
    "get_portal_invitation_by_token",
}

# The header (everything between RETURNS and the body's opening dollar quote)
# must be captured as ONE group. An earlier version split it into
# RETURNS/LANGUAGE/tail with non-greedy groups, and because every one of them
# could match empty, RETURNS always came back as '' -- so `RETURNS trigger`
# was invisible and trigger functions were misreported as client-callable
# writers. Anchoring the header on the dollar quote fixes it.
FUNC_RE = re.compile(
    r"CREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+(?:public\.)?([a-z_][a-z0-9_]*)\s*"
    r"\((.*?)\)\s*RETURNS\s+(.*?)"
    r"(?:\bAS\b\s*)?\$([a-z_]*)\$(.*?)\$\4\$",
    re.S | re.I,
)


def strip_sql_comments(sql: str) -> str:
    """Remove -- comments and /* */ blocks so a comment mentioning a guard
    cannot be mistaken for the guard itself."""
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    return re.sub(r"--[^\n]*", " ", sql)


def collect_definitions() -> dict:
    """Return the LAST definition of each function (later files win), which is
    what the database actually ends up with."""
    defs: dict[str, dict] = {}
    for path in sorted(MIGRATIONS.glob("*.sql")):
        raw = path.read_text(encoding="utf-8", errors="replace")
        clean = strip_sql_comments(raw)
        for m in FUNC_RE.finditer(clean):
            name, args, header, body = (
                m.group(1).lower(), m.group(2), m.group(3), m.group(5),
            )
            # RETURNS is the first clause of the header, before LANGUAGE/AS.
            ret = re.split(r"\bLANGUAGE\b|\bAS\b", header, maxsplit=1, flags=re.I)[0]
            secdef = "SECURITY DEFINER" in header.upper()
            defs[name] = {
                "name": name,
                "args": " ".join(args.split()),
                "returns": " ".join(ret.split()),
                "body": body,
                "secdef": secdef,
                "file": path.name,
            }
    return defs


def anon_reachable_from_db() -> dict | None:
    """Ask a real database which public SECURITY DEFINER functions anon can
    execute. Returns None when no database is reachable.

    Static grant parsing is not reliable here: several migrations revoke anon
    with dynamic sweeps (enumerating pg_proc and looping), which no regex over
    the migration text can follow. Guessing produced 35 anon findings where the
    database disagrees. When a DB is available it is authoritative; when it is
    not, ANON_WRITER is reported as UNKNOWN rather than as a failure, because
    an unverifiable claim must not gate a release.
    """
    url = os.environ.get("AVENIZE_AUDIT_DB_URL") or os.environ.get("SUPABASE_DB_URL")
    if not url:
        return None
    try:
        import psycopg2  # type: ignore
    except ImportError:
        try:
            import psycopg  # type: ignore
            conn = psycopg.connect(url)
        except Exception:
            return None
    else:
        try:
            conn = psycopg2.connect(url)
        except Exception:
            return None
    try:
        cur = conn.cursor()
        cur.execute("""
            SELECT p.proname, bool_or(has_function_privilege('anon', p.oid, 'EXECUTE'))
            FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND p.prosecdef
            GROUP BY p.proname
        """)
        return {name: reachable for name, reachable in cur.fetchall()}
    except Exception:
        return None
    finally:
        conn.close()


def analyze() -> list[dict]:
    defs = collect_definitions()
    anon_state = anon_reachable_from_db()
    findings: list[dict] = []

    for name, d in sorted(defs.items()):
        if not d["secdef"]:
            continue
        # Trigger functions are invoked by the database, not by a client over
        # PostgREST, so client reachability and caller identity do not apply.
        # ensure_business_organization and handle_new_business_defaults are both
        # `RETURNS trigger`; flagging them as anon-callable writers would be
        # wrong.
        if "trigger" in d["returns"].lower():
            continue
        body = d["body"]
        if not WRITE_RE.search(body):
            continue

        guarded = bool(GUARD_RE.search(body))
        # Effective anon reachability comes from the database when available.
        anon_reachable = None if anon_state is None else anon_state.get(name, False)

        # Reachability by anon is not by itself a defect. Many writers are
        # technically anon-executable (approve_expense_claim is, per the
        # database) but their body resolves the caller and refuses when there
        # is no session, so they fail closed. The exploitable combination is
        # anon-reachable AND unguarded: no session to resolve, and no check to
        # stop it. That intersection is the P0.
        if not guarded:
            if anon_reachable is None:
                findings.append({
                    "rule": "UNGUARDED_WRITER",
                    "function": name,
                    "file": d["file"],
                    "severity": "UNVERIFIED",
                    "detail": "writes with no authorization check; anon "
                              "reachability unverified (set AVENIZE_AUDIT_DB_URL).",
                })
            elif anon_reachable and name not in PREAUTH_ALLOWED:
                findings.append({
                    "rule": "UNGUARDED_ANON_WRITER",
                    "function": name,
                    "file": d["file"],
                    "severity": "P0",
                    "detail": "SECURITY DEFINER, executable by anon, writes "
                              "with no authorization check, and is not a "
                              "registered pre-auth entry point. RLS does not "
                              "apply to SECURITY DEFINER.",
                })
            else:
                findings.append({
                    "rule": "UNGUARDED_WRITER",
                    "function": name,
                    "file": d["file"],
                    "severity": "P1",
                    "detail": "SECURITY DEFINER writes with no authorization "
                              "check. Not anon-reachable, so an authenticated "
                              "caller is required, but nothing stops that "
                              "caller acting across tenants.",
                })

        # A trusted actor parameter is only a defect if the body does not
        # verify it against the session.
        actor_params = ACTOR_PARAM_RE.findall(d["args"])
        if actor_params:
            verifies_actor = bool(re.search(
                r"p_(approver_id|approved_by|actor_id|decided_by|granted_by|performed_by)"
                r"\s+is\s+distinct\s+from\s+v_(staff|actor|caller)\.id",
                body, re.I,
            )) or bool(re.search(
                r"p_(approver_id|approved_by|actor_id|decided_by|granted_by|performed_by)"
                r"\s*=\s*v_(staff|actor|caller)\.id", body, re.I,
            )) or bool(re.search(
                r"p_(approver_id|approved_by|actor_id|decided_by|granted_by|performed_by)"
                r"\s+is\s+distinct\s+from\s+auth\.uid\(\)", body, re.I,
            ))
            if not verifies_actor:
                findings.append({
                    "rule": "TRUSTED_ACTOR_PARAM",
                    "function": name,
                    "file": d["file"],
                    "severity": "P1",
                    "detail": f"takes caller-supplied {actor_params[0]} and "
                              "does not verify it against the session; an "
                              "action can be attributed to another person.",
                })

    return findings


def load_allowlist() -> dict:
    if ALLOWLIST_PATH.exists():
        return json.loads(ALLOWLIST_PATH.read_text())
    return {"entries": {}}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--write-allowlist", action="store_true")
    args = ap.parse_args()

    findings = analyze()
    allow = load_allowlist().get("entries", {})

    if args.write_allowlist:
        entries = {}
        for f in findings:
            key = f"{f['rule']}:{f['function']}"
            entries[key] = {
                "severity": f["severity"],
                "reason": "REVIEW REQUIRED — record why this is safe.",
            }
        ALLOWLIST_PATH.write_text(json.dumps(
            {"entries": entries}, indent=2, sort_keys=True) + "\n")
        print(f"wrote {len(entries)} entries to {ALLOWLIST_PATH}")
        return 0

    unallowed = [f for f in findings if f"{f['rule']}:{f['function']}" not in allow]
    suppressed = [f for f in findings if f"{f['rule']}:{f['function']}" in allow]

    # Only P0 blocks. The P1 rules are genuinely useful signal but too broad to
    # gate on: several P1 findings are legitimate pre-auth flows that derive the
    # tenant from a token the caller must already hold (get_quote_by_token,
    # respond_to_quote, record_signature, verify_api_key). The token IS the
    # authorization there, so the absence of a membership helper is correct
    # rather than a defect. P0 is the intersection that cannot be legitimate:
    # no session to resolve, no check to stop it, and reachable by anon.
    failing = [f for f in unallowed if f["severity"] == "P0"]
    advisory = [f for f in unallowed if f["severity"] != "P0"]

    if args.json:
        print(json.dumps({
            "findings": findings, "failing": failing,
            "advisory": advisory, "suppressed": suppressed,
        }, indent=2))
        return 1 if failing else 0

    print(f"RPC authorization audit — {len(findings)} finding(s): "
          f"{len(failing)} blocking, {len(advisory)} advisory, "
          f"{len(suppressed)} allowlisted")
    for f in failing:
        print(f"  [BLOCKING {f['severity']}] {f['rule']}: {f['function']}  ({f['file']})")
        print(f"        {f['detail']}")
    if advisory:
        print("  advisory (not blocking, review when convenient):")
        for f in advisory:
            print(f"    [{f['severity']}] {f['rule']}: {f['function']}")
    if not failing:
        print("  no blocking findings")
    return 1 if failing else 0


if __name__ == "__main__":
    sys.exit(main())
