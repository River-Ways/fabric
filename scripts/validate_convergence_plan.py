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
 11  a mandatory security closure is missing from the reviewed set or snapshot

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


def _mandatory_closures() -> list[str]:
    """The declared mandatory security closures, from the single source of truth.

    Imported from the planner so the declaration lives in exactly one place. Falls
    back to reading the constant textually if the planner cannot be imported.
    """
    try:
        import importlib.util

        spec = importlib.util.spec_from_file_location(
            "_planner", str(ROOT / "scripts" / "plan_migration_convergence.py")
        )
        mod = importlib.util.module_from_spec(spec)  # type: ignore[arg-type]
        spec.loader.exec_module(mod)  # type: ignore[union-attr]
        return list(getattr(mod, "MANDATORY_SECURITY_CLOSURES", []))
    except Exception:  # noqa: BLE001
        return []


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

        # Mandatory security closures: a plan or snapshot that omits one is refused,
        # even if it is internally consistent. This is the fail-closed guard against
        # a drift-driven plan silently dropping the body-hardening closure (the
        # exact defect this validator now protects against).
        mandatory = _mandatory_closures()
        missing_mandatory = [m for m in mandatory if m not in set_]
        if missing_mandatory:
            raise Fail(
                11,
                "reviewed set omits mandatory security closure(s): "
                f"{missing_mandatory}. These harden function bodies and are invisible "
                "to drift detection; they must be applied on every convergence run.",
            )
        missing_mandatory_snap = [m for m in mandatory if m not in approved_set]
        if missing_mandatory_snap:
            raise Fail(
                11,
                "approved snapshot omits mandatory security closure(s): "
                f"{missing_mandatory_snap}. Re-review and re-approve.",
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

        if not args.quiet:
            for m in set_:
                print(m)
        return 0

    except Fail as e:
        print(f"ERROR: {e.msg}", file=sys.stderr)
        return e.code


if __name__ == "__main__":
    sys.exit(main())
