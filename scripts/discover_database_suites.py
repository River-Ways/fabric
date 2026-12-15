#!/usr/bin/env python3
"""discover_database_suites.py — find database suites nothing actually runs.

Why this exists
---------------
A regression suite that exists on disk but is invoked by neither CI nor the local
runner provides zero protection while looking like coverage. That is not
hypothetical: it is how a P1 defect reached production.

`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` injected a raising
tenant guard into every SECURITY DEFINER function taking a `p_business_id`. Seven
functions declare that parameter `DEFAULT NULL` and treat NULL as "the caller's
own business"; the injected guard raised before their bodies could resolve it, so
`create_invoice(p_business_id => NULL)` — the path `src/pages/FinanceNigeria.tsx`
actually calls — failed with NOT_AUTHORIZED. The only two suites that exercise
`create_invoice` were `05_redteam_hardening` (asserts the privilege, never calls
the function) and `14_operational_business_graph_e2e`. Both were orphaned, so a
66-gate local matrix and a green CI both missed it.

`check_local_ci_parity.py` cannot catch this: it compares CI against the local
runner, so a suite that is in NEITHER is invisible to it. Discovery must start
from the filesystem, not from the two lists.

What this checks
----------------
Every `tests/database/*.sql` must be accounted for by at least one of:

  * invoked by a workflow (`.github/workflows/*.yml`), or
  * listed in `verify-local-ci.sh` as a `db_specs` entry, or
  * recorded in `tests/database/suite_manifest.json` with a classification.

An unrecorded suite fails the gate. The manifest is a ratchet, not a permission
slip: it names what is known, why it is not wired, and what would change that.
Adding a new suite to disk without wiring it is a hard failure.

Classifications
---------------
  wired               invoked by CI and/or the local runner (computed, not stored)
  runnable-orphan     executes cleanly against a fresh chain; should be wired
  harness-dependent   needs a tool the base image lacks (e.g. pgTAP), or live data
  stale-scaffold      predates the current schema and cannot run as written

Usage:
  python3 scripts/discover_database_suites.py            # check
  python3 scripts/discover_database_suites.py --list     # print the inventory
Exit 0 = every suite accounted for, 1 = an unrecorded suite exists.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SUITE_DIR = ROOT / "tests" / "database"
WORKFLOWS = ROOT / ".github" / "workflows"
LOCAL_RUNNER = ROOT / "scripts" / "verify-local-ci.sh"
MANIFEST = SUITE_DIR / "suite_manifest.json"

# A workflow may name a suite as `tests/database/xx.sql`, as a bare `xx` in a
# matrix list, or as `db:xx` in the local runner.
RE_PATH = re.compile(r"tests/database/([0-9][a-z0-9_]*)\.sql")
RE_BARE = re.compile(r"^\s*-?\s*([0-9][a-z0-9_]+)\s*$", re.M)
RE_DB_PREFIX = re.compile(r"\bdb:([0-9][a-z0-9_]+)\b")

# Files in tests/database/ that are infrastructure, not suites: the minimal
# Supabase-compatible surface applied before the migration chain on bare
# postgres. It has no assertions, so "unwired" is the correct state.
NON_SUITES = {"ci_shim"}


def on_disk() -> set[str]:
    return {p.stem for p in SUITE_DIR.glob("*.sql")} - NON_SUITES


def wired() -> set[str]:
    """Suites some workflow or the local runner actually invokes.

    Two naming conventions exist and both must be recognised, or the checker
    reports suites as orphaned that are in fact wired:

      * `db:<spec>`            — a run_gate / skipped call in the local runner
      * a bare `<spec>`        — an entry in the runner's `db_specs=(...)` array
      * `tests/database/x.sql` — an explicit path in a workflow
      * a bare `<spec>`        — a matrix/list entry inside a workflow
    """
    found: set[str] = set()

    for wf in WORKFLOWS.glob("*.yml"):
        text = wf.read_text(encoding="utf-8", errors="replace")
        found |= set(RE_PATH.findall(text))
        # Matrix / list entries inside a database-tests job only.
        if "database" in text or "migration" in text:
            for block in re.findall(
                r"(?:specs|suites|matrix)\s*:\s*\n((?:\s*-[^\n]*\n)+)", text
            ):
                found |= set(RE_BARE.findall(block))

    if LOCAL_RUNNER.exists():
        text = LOCAL_RUNNER.read_text(encoding="utf-8", errors="replace")
        found |= set(RE_DB_PREFIX.findall(text))
        # The db_specs array holds bare spec names, one per line.
        for block in re.findall(
            r"db_specs\s*\+?=\s*\(\s*\n((?:[^\n]*\n)+?)\s*\)", text
        ):
            found |= set(RE_BARE.findall(block))

    return found


def load_manifest() -> dict:
    if not MANIFEST.exists():
        return {"suites": {}}
    return json.loads(MANIFEST.read_text(encoding="utf-8"))


def main() -> int:
    disk = on_disk()
    live = wired()
    manifest = load_manifest()
    recorded = manifest.get("suites", {})

    orphans = sorted(disk - live)
    unrecorded = [s for s in orphans if s not in recorded]
    stale = [s for s in recorded if s not in disk]

    if "--list" in sys.argv:
        print(f"on disk: {len(disk)}  wired: {len(disk & live)}  orphaned: {len(orphans)}")
        for s in sorted(disk):
            if s in live:
                state = "wired"
            else:
                state = recorded.get(s, {}).get("classification", "UNRECORDED")
            print(f"  {state:<18} {s}")
        return 0

    failed = False

    if unrecorded:
        failed = True
        print("database suite discovery: FAIL — unrecorded orphaned suite(s)")
        print("  These exist on disk and are invoked by nothing. Either wire them")
        print("  into ci.yml / verify-local-ci.sh, or record them in")
        print(f"  {MANIFEST.relative_to(ROOT)} with a classification and reason:")
        for s in unrecorded:
            print(f"    - {s}")
    else:
        print(f"database suite discovery: PASS — {len(disk)} suites, "
              f"{len(disk & live)} wired, {len(orphans)} recorded as known")

    if stale:
        failed = True
        print("database suite discovery: FAIL — manifest names suites not on disk")
        for s in stale:
            print(f"    - {s} (remove it from the manifest)")

    if failed:
        return 1

    by_class: dict[str, int] = {}
    for s in orphans:
        c = recorded.get(s, {}).get("classification", "unknown")
        by_class[c] = by_class.get(c, 0) + 1
    if by_class:
        print("  known orphans by classification: "
              + ", ".join(f"{k}={v}" for k, v in sorted(by_class.items())))
    return 0


if __name__ == "__main__":
    sys.exit(main())
