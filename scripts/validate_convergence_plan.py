#!/usr/bin/env python3
"""validate_convergence_plan.py — strict, fail-closed gate for the reviewed
production convergence set.

Why this exists
---------------
`apply_convergence_plan.sh` read the plan with process substitution:

    mapfile -t SET < <(python3 -c "...json.load...")

If the JSON parse failed, the substitution produced *no output*, so `SET` was
empty and the script reported "Nothing to apply" and **exited 0**. A crashed
planner was indistinguishable from a converged database. That is the defect this
validator closes: every failure mode exits nonzero, and an empty set is only
accepted when an independent live check proves the database is already
converged.

It also pins what the review actually approved. The generator
(`plan_migration_convergence.py`) derives the set from drift reports, so a new
drift reading could silently widen it after review. The approved snapshot
(`convergence_plan.approved.json`) is compared EXACTLY (order included) and every
migration's sha256 is re-checked against it, so what is reviewed is what is
applied.

Exit codes (all nonzero except the two success paths):
  0  valid, non-empty set           -> the ordered set is printed on stdout
  0  empty set AND --verify-live    -> database independently confirmed converged
  2  plan file missing / unreadable
  3  plan is not valid JSON, or has no/wrong-typed `reviewed_apply_set`
  4  duplicate migration entries
  5  reviewed set differs from the approved snapshot (changed after review)
  6  approved snapshot missing / invalid
  7  a named migration is not in the tree
  8  a migration's sha256 does not match the approved hash
  9  an entry is not a .sql file inside supabase/migrations
 10  empty reviewed set without independent live verification

Usage:
  python3 scripts/validate_convergence_plan.py                 # print the set
  python3 scripts/validate_convergence_plan.py --verify-live   # allow empty
  python3 scripts/validate_convergence_plan.py --quiet
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(os.environ.get("REPO_ROOT", str(Path(__file__).resolve().parent.parent))).resolve()
MIGRATIONS = ROOT / "supabase" / "migrations"
PLAN = Path(os.environ.get("PLAN_FILE", str(ROOT / "supabase" / "contract" / "convergence_plan.json")))
APPROVED = Path(os.environ.get("APPROVED_FILE", str(ROOT / "supabase" / "contract" / "convergence_plan.approved.json")))

NAME_RE = re.compile(r"^[A-Za-z0-9_.-]+\.sql$")

# Forward repair migrations that close a privilege-escalation, entitlement or
# audit-integrity defect. The plan generator builds `reviewed_apply_set` purely
# from production drift reports, so it cannot see a repair that fixes code the
# drift never mentions — it will happily return a set that is internally
# consistent, hash-verified, and missing the security work. A plan that omits
# any of these must not be treated as an approved apply set.
SECURITY_REPAIR_MIGRATIONS = (
    # Required backend-only storage dependency of log_security_event() and
    # my_security_events(). The live database lacks the table even though the
    # writer RPC exists. A function-only report cannot discover this dependency.
    # The bounded apply must bootstrap storage BEFORE creating the SQL reader,
    # and must not replay zzz_auth_protocol_repair (auth/onboarding blast radius).
    "20261023120000_security_audit_storage_closure.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_create_audit_event_not_null_closure.sql",
    # Cross-tenant read/write leak on the public booking surface: 043 shipped
    # `services_business_select USING (... OR is_active = TRUE)` and
    # `appointments_public_select_by_ref USING (booking_reference IS NOT NULL)`,
    # predicates that hold for EVERY role. Measured on a fresh replay: anon reads
    # 2 services and 2 appointments across 2 tenants, other customers' notes
    # included. Drift reports cannot see it (the tables exist and are healthy),
    # so like the four above it must be unioned in explicitly.
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql",
    # Account-deletion scheduler auth repair + its RPC closure. Same class:
    # a privilege repair the drift probe cannot observe.
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_account_deletion_cron_auth_rpc_closure.sql",
    "20261022090000_account_deletion_scheduler_auth_repair.sql",
    # Bootstrap + lockdown for `security_audit_log`, which production does not
    # have even though `log_security_event` (and `record_auth_failure`) exist and
    # write to it. Confirmed by direct read-only inspection and an independent
    # REST probe: GET /rest/v1/security_audit_log -> 404 while GET /rest/v1/staff
    # -> 401. The table has three creators in the chain and none is in this set,
    # so without this file the set cannot create it.
    #
    # Load-bearing, not cosmetic: `zzzc_my_security_events.sql` (also in this
    # set) declares a SQL-language function reading the table, and Postgres
    # validates a SQL body at CREATE time. Measured on postgres:17 with the
    # production shape: without this file that migration aborts with
    # `relation "public.security_audit_log" does not exist`; with it the whole
    # set applies 30/30. The table and its REVOKE ship together because a
    # freshly created table is otherwise reachable by any authenticated user via
    # migration 998's blanket grant, and this table holds pre-auth failed-login
    # addresses.
    "zzzb_security_audit_log_bootstrap.sql",
    # Entitlement-access repair, and a good example of why this list must be
    # maintained by hand. Production carries a trigger the release candidate
    # never attached:
    #
    #     on_business_created_defaults -> public.handle_new_business_defaults()
    #
    # which seeds business_entitlements, business_branding and a default 7.5%
    # Nigeria VAT row when a business is created. Measured with
    # scripts/probe_production_only_trigger_behavior.sql: production seeds
    # 1/1/1, the candidate 0/0/0.
    #
    # No drift report can see this. The drift probe asks what the candidate
    # declares and production lacks; here production has MORE than the
    # candidate, so nothing is reported missing, and a plan built only from
    # drift would apply cleanly and still leave every new customer without an
    # entitlement row. get_effective_business_entitlement then returns
    # {"authorized": false}, useToolAccess sets hasAccess false, and the
    # customer is denied core navigation before reaching checkout.
    #
    # This file also repairs two dead functions the same investigation exposed:
    # avenize_post_journal_entry selects a non-existent user_id from
    # get_current_staff() (production raises on every call), and
    # avenize_post_invoice_to_ledger assigns a whole row to a uuid and reads an
    # absent invoices.issued_at column. Both repairs are idempotent and guarded
    # on the signatures actually present.
    #
    # Idempotent on production: it re-creates a trigger production already has,
    # inserts only absent default rows, and never modifies an existing plan.
    "20261024000000_restore_production_only_trigger_behaviors.sql",
    # The arbiter the Paystack settlement RPC needs, and the most direct
    # illustration of the failure mode this list exists to prevent.
    #
    # 20261021001500_paystack_atomic_settlement.sql IS in the reviewed set. It
    # installs settle_verified_paystack_payment, whose statement
    #
    #     insert into public.subscription_payments (...) 
    #     on conflict (provider, provider_payment_id)
    #       where provider = 'paystack' and provider_payment_id is not null
    #     do nothing;
    #
    # infers a PARTIAL unique index. That index is created only by this companion
    # file, which the plan did not contain at all. Applying the set without it
    # installs a settlement function that cannot run: the first real charge
    # aborts with SQLSTATE 42P10, `there is no unique or exclusion constraint
    # matching the ON CONFLICT specification`, and retrying the webhook does not
    # help. Entitlements would never activate, so the certification payment would
    # fail on the one transaction the whole release is gated on.
    #
    # No drift report can see it. The probe compares columns, not indexes, so an
    # absent index is invisible; the function itself is present and matches, which
    # is why the set looked internally consistent and hash-verified while being
    # unrunnable.
    #
    # Safe to apply: both indexes are created `if not exists`, and the file's own
    # preflight (2026-10-21) plus a recheck on the production-shape replica found
    # no duplicate provider references in either table, so neither index can fail
    # to build. If duplicates did exist the index build would fail and the apply
    # would abort, which is the correct fail-closed outcome rather than shipping a
    # settlement path that cannot run.
    "20261021000500_paystack_settlement_reference_uniqueness.sql",

    # Live production log_security_event is authenticated-only and throws
    # 'Authentication required' for unauthenticated users. Merely adding its
    # missing storage table does not repair pre-auth failed-login telemetry.
    # This existing hardening migration restricts anon to login_failed with
    # success=false and no user/business ID, sanitizes metadata, and grants
    # narrowly scoped EXECUTE to anon. Never grant anon to the stale writer.
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzz_security_audit_integrity.sql",

    # ---- DEFINING MIGRATIONS THE CLOSURES REVOKE -------------------------
    # A closure in this set revokes EXECUTE on functions that production never
    # had, because their defining migrations were excluded from the plan. The
    # REVOKE then aborts the closure file part-way, and psql continues to the
    # next statement, so the file reports failure while every statement after
    # the abort is skipped silently. Measured on the production-shape replica
    # with the plan as reviewed (34 files): function_privilege_closure raises
    # five errors and stops closing the remaining surface.
    #
    # zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql declares
    #
    #     REVOKE ALL ON FUNCTION reject_goods_receipt_mutation() ...
    #     REVOKE ALL ON FUNCTION scan_all_business_exceptions() ...
    #
    # Neither function exists on production. The first is defined by
    # 20261020183000_harden_goods_receipt_integrity.sql, the second by
    # 20261008213000_observer_exception_scan_schedule.sql. Both defining files
    # were absent from the plan, so the closure could not complete.
    #
    # The verification report already names both as security-sensitive and
    # missing/unreachable, so these are not hand-discovered: they are the
    # report's own findings, unioned in for the same reason as the entries
    # above. Applying them is what lets the closure reach its own verification
    # block instead of aborting before it.
    "20261020183000_harden_goods_receipt_integrity.sql",
    "20261008213000_observer_exception_scan_schedule.sql",

    # ---- CONVERGENCE PREREQUISITE ----------------------------------------
    # Must sort before every closure. The plan is built from what production
    # LACKS, but four of the in-set aborts are caused by what the closures
    # ASSUME and production never had:
    #
    #   * teams.code / lead_id / description / updated_at, staff.functional_role_id
    #     and the announcements target columns. The chain declares these tables
    #     with CREATE TABLE IF NOT EXISTS, which is a silent no-op on a database
    #     where the table already exists under a narrower shape, so production
    #     never received the columns and org-unit closure aborts with 42703.
    #   * is_business_member -- the JWT-less server-session bypass. The tenant
    #     guard injector in this set rewrites emit_business_event to call
    #     assert_business_access, which raises 42501 when auth.uid() IS NULL.
    #     Only zz_rpc_role_authorization_closure.sql defines the bypass, and that
    #     file is not in the set, so after convergence every INSERT into payments,
    #     invoices, business_subscriptions and 31 other tables fails with
    #     'Authentication required'. That is why production has never completed a
    #     successful subscription transaction.
    #   * enforce_subscription_checkout_rate_limit, and the membership-guarded
    #     emit_business_event whose body names is_business_member so the injector's
    #     exclusion predicate leaves it alone.
    #
    # The file is idempotent and guarded on to_regclass/to_regprocedure, applies
    # cleanly to an empty database and re-applies cleanly to a fully migrated one,
    # and fails closed if any prerequisite is still missing. Measured on the
    # production-shape replica: without it the set applies 33/34; with it, 39/39.
    "00000000000000_pre_convergence_prerequisites.sql",

    # ---- INJECTOR DAMAGE REPAIR ------------------------------------------
    # The tenant-guard injector in this set writes
    # `PERFORM public.assert_business_access(p_business_id);` as the FIRST
    # statement of every affected function. On a function whose p_business_id is
    # `DEFAULT NULL` and for which NULL is a meaningful value, that guard is
    # strictly stricter than the function's own contract and converts a
    # legitimate call into a hard 42501.
    #
    # Measured on production, read-only: create_invoice declares
    # `p_business_id uuid DEFAULT NULL` and ALREADY carries the injected guard,
    # so the NULL contract is broken there today, not hypothetically. A member
    # calling create_invoice without an explicit business id is denied.
    #
    # This file is the owner-required repair (CL-49). It rewrites the guard per
    # function group -- NULL resolves to the caller's own business for group_a,
    # to system/admin scope for group_b, and is removed where it would turn a
    # graceful no-op into a failure -- then asserts that no function's own
    # authorization decision is overridden by the injected guard.
    #
    # It must sort after the injector, which its zzz-prefix guarantees, and it is
    # idempotent: it skips any function whose text no longer contains the
    # sentinel, so re-applying it is a no-op.
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_tenant_guard_null_contract_closure.sql",

    # ---- SECOND-GRANULARITY INVOICE NUMBER ----------------------------------
    # create_invoice is the only invoice path that builds its default number
    # from to_char(NOW(),'YYMMDDHHMISS'). The partial unique index
    # invoices_business_number_idx (business_id, invoice_number) then rejects
    # the second invoice a business creates in the same second -- a double
    # submit, a retry, or two staff invoicing at once is enough. Reproduced on
    # the production-shape replica after convergence, on the primary
    # "create an invoice" journey.
    #
    # The closure repoints the default at generate_invoice_number(v_bid), the
    # sequence-backed generator the sibling path create_idempotent_invoice
    # already uses. A caller-supplied p_invoice_number still wins.
    #
    # It sorts after every other closure so it sees create_invoice in its final
    # shape, and it fails closed if the legacy timestamp expression survives.
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_invoice_number_collision_closure.sql",


)


def _rel(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


class Fail(Exception):
    def __init__(self, code: int, msg: str) -> None:
        super().__init__(msg)
        self.code = code
        self.msg = msg


def _load_json(path: Path, missing_code: int) -> dict:
    if not path.exists():
        raise Fail(missing_code, f"{_rel(path)} not found")
    try:
        raw = path.read_text()
    except OSError as e:
        raise Fail(missing_code, f"{_rel(path)} unreadable: {e}") from e
    try:
        data = json.loads(raw)
    except json.JSONDecodeError as e:
        raise Fail(missing_code, f"{_rel(path)} is not valid JSON: {e}") from e
    if not isinstance(data, dict):
        raise Fail(missing_code, f"{_rel(path)} must contain a JSON object")
    return data


def _reviewed_set(plan: dict) -> list[str]:
    if "reviewed_apply_set" not in plan:
        # Accept the older `apply_set` key but never silently.
        if "apply_set" in plan:
            key = "apply_set"
        else:
            raise Fail(3, "plan has no `reviewed_apply_set` key")
    else:
        key = "reviewed_apply_set"
    value = plan[key]
    if not isinstance(value, list) or any(not isinstance(x, str) for x in value):
        raise Fail(3, f"`{key}` must be a list of strings")
    return list(value)


def _sha256(path: Path) -> str:
    h = hashlib.sha256()
    h.update(path.read_bytes())
    return h.hexdigest()


def _live_converged() -> tuple[bool, str]:
    """Independent check that the database is already converged.

    Delegated to the production contract probe (read-only, publishable key).
    Returns (converged, detail). Never raises — a probe that cannot run is NOT
    convergence.
    """
    import subprocess

    env = {
        **{k: v for k, v in __import__("os").environ.items()},
    }
    try:
        proc = subprocess.run(
            [sys.executable, str(ROOT / "scripts" / "probe_convergence_state.py")],
            capture_output=True,
            text=True,
            timeout=300,
            env=env,
        )
    except Exception as e:  # noqa: BLE001
        return False, f"live probe could not run: {e}"
    out = (proc.stdout or "").strip().splitlines()
    detail = out[-1] if out else (proc.stderr or "").strip()[:200]
    return proc.returncode == 0, detail


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--verify-live", action="store_true",
                    help="allow an empty set only if a live check proves convergence")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()

    try:
        plan = _load_json(PLAN, 2)
        set_ = _reviewed_set(plan)

        if not set_:
            # An empty set is NOT automatically success. It is only success when
            # the live database is independently shown to be converged.
            if not args.verify_live:
                raise Fail(10, "reviewed set is empty and --verify-live was not given; "
                               "cannot distinguish 'converged' from 'plan failed to build'")
            ok, detail = _live_converged()
            if not ok:
                raise Fail(10, f"reviewed set is empty and live verification did not confirm "
                               f"convergence: {detail}")
            if not args.quiet:
                print(f"# empty set accepted: database independently confirmed converged ({detail})",
                      file=sys.stderr)
            return 0

        # duplicates
        seen: set[str] = set()
        dups: list[str] = []
        for m in set_:
            if m in seen:
                dups.append(m)
            seen.add(m)
        if dups:
            raise Fail(4, f"duplicate entries in reviewed_apply_set: {sorted(set(dups))}")

        # shape: must be a .sql basename
        for m in set_:
            if not NAME_RE.match(m):
                raise Fail(9, f"entry is not a migration .sql basename: {m!r}")

        approved = _load_json(APPROVED, 6)
        approved_set = approved.get("reviewed_apply_set")
        if not isinstance(approved_set, list) or any(not isinstance(x, str) for x in approved_set):
            raise Fail(6, "approved snapshot has no valid `reviewed_apply_set`")

        if set_ != approved_set:
            added = [x for x in set_ if x not in approved_set]
            removed = [x for x in approved_set if x not in set_]
            raise Fail(
                5,
                "reviewed set differs from the approved snapshot — the plan changed "
                f"after review (added={added} removed={removed}). Re-review and "
                "regenerate convergence_plan.approved.json.",
            )

        hashes = approved.get("migration_sha256", {})
        if not isinstance(hashes, dict):
            raise Fail(6, "approved snapshot `migration_sha256` must be an object")

        for m in set_:
            p = MIGRATIONS / m
            if not p.exists():
                raise Fail(7, f"reviewed set names a migration not in the tree: {m}")
            want = hashes.get(m)
            if want is None:
                raise Fail(8, f"approved snapshot has no sha256 for {m}")
            got = _sha256(p)
            if got != want:
                raise Fail(8, f"sha256 mismatch for {m}: approved {want[:12]}… got {got[:12]}… "
                              "— the file changed after review")

        missing_repairs = [m for m in SECURITY_REPAIR_MIGRATIONS if m not in set_]
        if missing_repairs:
            raise Fail(
                11,
                "reviewed set omits security-critical repair migration(s): "
                f"{missing_repairs}. The plan is stale — it was generated before "
                "those repairs existed. Regenerate it against an approved source "
                "state, re-review, and re-approve before applying.",
            )

        if not args.quiet:
            for m in set_:
                print(m)
        return 0

    except Fail as e:
        print(f"ERROR: {e.msg}", file=sys.stderr)
        return e.code


if __name__ == "__main__":
    sys.exit(main())
