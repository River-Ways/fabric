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
 11  reviewed set omits a security-critical repair
 12  plan or approval summary count does not equal the reviewed set
 13  the generated apply-set runbook is stale relative to the plan
 15  approval is not bound to the current probe artifact / candidate / manifest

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
    # Live production log_security_event is authenticated-only and throws
    # 'Authentication required' for unauthenticated users. Merely adding its
    # missing storage table does not repair pre-auth failed-login telemetry.
    # This existing hardening migration restricts anon to login_failed with
    # success=false and no user/business ID, sanitizes metadata, and grants
    # narrowly scoped EXECUTE to anon. Never grant anon to the stale writer.
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzz_security_audit_integrity.sql",
    # Restores internal-caller reachability for the RPCs that the tenant-guard
    # injectors over-guarded. `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql`
    # IS in this set, and it injects an UNCONDITIONAL
    # `PERFORM public.assert_business_access(p_business_id)` as the first
    # statement of every SECURITY DEFINER plpgsql function taking
    # `p_business_id`. That helper resolves the caller through `auth.uid()`, so
    # for a trigger, pg_cron job, service-role edge function or webhook (no JWT)
    # the injected guard RAISES before the body runs — the function's own,
    # usually more precise, membership guard is never reached.
    #
    # Drift reports cannot see this: every function exists and is healthy, and
    # the defect is only observable by CALLING the function from a JWT-less
    # session. Measured on a fresh 495-migration chain: 111 functions were
    # injected, 101 of which already carried their own guard. Reproduced
    # consequences include `link_entities` (the relationship graph becomes
    # unreachable from the event bus) and `apply_verified_paddle_lifecycle`
    # (a Paddle lifecycle webhook can never settle). Applying this set WITHOUT
    # this file therefore INSTALLS the defect the set is meant to close.
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_internal_caller_guard_restoration.sql",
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

        # A checksum-approved list is not trustworthy if either document's
        # own displayed count describes a different package. Historical test
        # fixtures without a summary remain supported; any supplied summary
        # MUST agree with the actual list (never accept a stale count).
        for label, document in (("plan", plan), ("approved snapshot", approved)):
            if "summary" in document:
                summary = document["summary"]
                if not isinstance(summary, dict):
                    raise Fail(12, f"{label} summary must be an object")
                reported = summary.get("reviewed_apply_migrations")
                if type(reported) is not int or reported != len(set_):
                    raise Fail(
                        12,
                        f"{label} summary.reviewed_apply_migrations={reported!r} "
                        f"but reviewed_apply_set has {len(set_)} entries. "
                        "Rebuild, review and reapprove the package; do not apply.",
                    )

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

        # Provenance binding (issue #614). The set and its per-migration hashes
        # were already pinned, but the EVIDENCE that produced them was not: the
        # probe artifact was gitignored, so the approved scope could not be
        # independently re-derived. Re-derive the approval from the committed
        # artifact and refuse if any bound input moved -- a stale probe, a swapped
        # project, a changed manifest, or a dropped security repair.
        sys.path.insert(0, str(ROOT / "scripts"))
        try:
            from provenance_artifacts import (  # noqa: PLC0415
                ProvenanceError,
                assert_approval_current,
                load_artifact,
            )
        except ImportError as exc:  # pragma: no cover - only if the module is absent
            raise Fail(15, f"provenance module unavailable: {exc}") from exc
        try:
            artifact = load_artifact()
            assert_approval_current(approved, plan, artifact)
        except ProvenanceError as exc:
            raise Fail(
                15,
                f"approval is not bound to current evidence: {exc}",
            ) from exc

        # The apply-set runbook is a generated document. A generated document
        # without a generator drifts into a hand-maintained one wearing a
        # generated label -- which is how it came to describe a 23-migration set
        # while the plan held 31, omitting the entire pre-ads security package.
        # An operator following it would have applied 8 fewer migrations than
        # were reviewed and approved. Checked here so the plan is never applied
        # against a runbook that describes a different set.
        runbook = ROOT / "docs" / "operations" / "CONVERGENCE_APPLY_SET_RUNBOOK.md"
        gen = ROOT / "scripts" / "generate_apply_set_runbook.py"
        if gen.exists() and runbook.exists():
            import subprocess

            proc = subprocess.run(
                [sys.executable, str(gen), "--check"],
                capture_output=True,
                text=True,
            )
            if proc.returncode != 0:
                raise Fail(
                    13,
                    "the generated apply-set runbook is stale relative to the plan "
                    f"({proc.stderr.strip() or proc.stdout.strip()}). "
                    "Run: python3 scripts/generate_apply_set_runbook.py",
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
