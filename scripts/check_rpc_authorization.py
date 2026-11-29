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
    "log_security_event",
    "get_invite_info",
    "accept_invite",
    "validate_sso_domain",
    "provision_sso_user",
    "verify_portal_session",
    "get_portal_invitation_by_token",
    # --- Reviewed pre-auth writers, recorded with the closure migration ---
    # zzzzzzzzzzzzzzzzzzzzzzzzzz_anon_reachable_writer_closure.sql closes every
    # other anon-reachable unguarded writer. These two stay reachable on purpose:
    #
    # accept_portal_invitation   — the customer-portal token flow. `p_token` is a
    #   256-bit gen_random_bytes(32) value issued by generate_portal_invitation,
    #   which is the authorization, in the same shape as record_signature /
    #   respond_to_quote / verify_api_key. No caller exists in the repository yet,
    #   so nothing depends on the grant either way; it is listed so the decision
    #   is explicit rather than an oversight.
    # record_otp_verification    — the pre-auth OTP verification step. The send
    #   and verify calls are brokered by the send-sms Edge Function as the
    #   service role, and the function only mutates the row matching the supplied
    #   pin_id, so it cannot reach another tenant's record without knowing the
    #   pin. Left reachable because refusing a wrong code and confirming a right
    #   one is the entire purpose of the flow.
    "accept_portal_invitation",
    "record_otp_verification",
}

# The header (everything between RETURNS and the body's opening dollar quote)
# must be captured as ONE group. An earlier version split it into
# RETURNS/LANGUAGE/tail with non-greedy groups, and because every one of them
# could match empty, RETURNS always came back as '' -- so `RETURNS trigger`
# was invisible and trigger functions were misreported as client-callable
# writers. Anchoring the header on the dollar quote fixes it.
#
# The TRAILER (group 6) is everything between the body's closing dollar quote
# and the statement terminator. It is required, not cosmetic: PostgreSQL
# accepts the function options either before the body
#
#     RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$ ... $$;
#
# or after it
#
#     RETURNS void AS $$ ... $$ LANGUAGE plpgsql SECURITY DEFINER;
#
# and 309 of this repository's functions use the trailing form. Reading only
# the header therefore classified them as SECURITY INVOKER, so the scanner
# never evaluated them at all -- it saw 312 of the database's 547 SECURITY
# DEFINER functions and reported "0 blocking" while an unauthenticated caller
# could write through submit_timesheet, send_notification and
# update_account_balances. Both positions must be read.
FUNC_RE = re.compile(
    r"CREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+(?:public\.)?([a-z_][a-z0-9_]*)\s*"
    r"\((.*?)\)\s*RETURNS\s+(.*?)"
    r"(?:\bAS\b\s*)?\$([a-z_]*)\$(.*?)\$\4\$"
    r"([^;]*);",
    re.S | re.I,
)


def strip_sql_comments(sql: str) -> str:
    """Remove -- comments and /* */ blocks so a comment mentioning a guard
    cannot be mistaken for the guard itself."""
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    return re.sub(r"--[^\n]*", " ", sql)


def normalize_args(args: str) -> str:
    """Normalize an argument list so a signature parsed from migration text
    matches pg_get_function_identity_arguments()."""
    return re.sub(r"\s+", " ", args).strip().lower()


def collect_definitions() -> dict:
    """Return the LAST definition of each function (later files win), which is
    what the database actually ends up with."""
    defs: dict[str, dict] = {}
    for path in sorted(MIGRATIONS.glob("*.sql")):
        raw = path.read_text(encoding="utf-8", errors="replace")
        clean = strip_sql_comments(raw)
        for m in FUNC_RE.finditer(clean):
            name, args, header, body, trailer = (
                m.group(1).lower(), m.group(2), m.group(3), m.group(5), m.group(6),
            )
            # RETURNS is the first clause of the header, before LANGUAGE/AS.
            ret = re.split(r"\bLANGUAGE\b|\bAS\b", header, maxsplit=1, flags=re.I)[0]
            # Options may precede the body (header) or follow it (trailer).
            # Reading only the header missed the trailing form, which is the
            # majority style in this repository.
            options = f"{header}\n{trailer}"
            secdef = "SECURITY DEFINER" in options.upper()
            # Key by FULL SIGNATURE, not bare name. Two overloads of the same
            # name can differ in SECURITY DEFINER and in authorization; keying
            # by name kept only the last one seen, so an unreviewed overload
            # escaped the audit entirely.
            sig = f"{name}({normalize_args(args)})"
            defs[sig] = {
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
        # Per-signature, so each overload is assessed on its OWN grants. A
        # name-level bool_or would mark every overload reachable as soon as
        # one was, and a LIMIT 1 revoke would leave the rest executable.
        cur.execute("""
            SELECT p.proname || '(' || regexp_replace(
                     pg_get_function_identity_arguments(p.oid), '\\s+', ' ', 'g') || ')' AS sig,
                   has_function_privilege('anon', p.oid, 'EXECUTE') AS reachable
            FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND p.prosecdef
        """)
        state: dict[str, bool] = {}
        for sig, reachable in cur.fetchall():
            state[sig] = reachable
        # Name-level fallback, deliberately conservative (TRUE if ANY overload
        # is reachable). If a signature fails to match the parser's form we
        # must not report a function as LESS reachable than it really is.
        cur.execute("""
            SELECT p.proname, bool_or(has_function_privilege('anon', p.oid, 'EXECUTE'))
            FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND p.prosecdef
            GROUP BY p.proname
        """)
        for name, reachable in cur.fetchall():
            state.setdefault(name, reachable)
        return state
    except Exception:
        return None
    finally:
        conn.close()


def analyze() -> list[dict]:
    defs = collect_definitions()
    anon_state = anon_reachable_from_db()
    findings: list[dict] = []

    for sig, d in sorted(defs.items()):
        name = d["name"]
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
        anon_reachable = (None if anon_state is None
                          else anon_state.get(sig, anon_state.get(name, False)))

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
                    "function": sig,
                    "file": d["file"],
                    "severity": "UNVERIFIED",
                    "detail": "writes with no authorization check; anon "
                              "reachability unverified (set AVENIZE_AUDIT_DB_URL).",
                })
            elif anon_reachable and name not in PREAUTH_ALLOWED:
                findings.append({
                    "rule": "UNGUARDED_ANON_WRITER",
                    "function": sig,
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
                    "function": sig,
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
                    "function": sig,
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
    # FAIL CLOSED. An UNVERIFIED finding means a DB URL was supplied and
    # reachability could NOT be read (driver missing, connection refused, bad
    # credentials). Treating that as "not blocking" is the same fail-open shape
    # as the original defect: the gate reports clean precisely when it cannot
    # see. Verified: with psycopg2 absent and AVENIZE_AUDIT_DB_URL set, every
    # finding came back UNVERIFIED and the gate still printed "no blocking".
    if os.environ.get("AVENIZE_AUDIT_DB_URL"):
        failing = [f for f in unallowed
                   if f["severity"] in ("P0", "UNVERIFIED")]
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
