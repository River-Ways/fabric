#!/usr/bin/env python3
"""check_local_ci_parity.py — the local runner must not silently cover less than CI.

Why this exists
---------------
`scripts/verify-local-ci.sh` is the zero-cost way to verify a change while the
GitHub Actions allowance is exhausted, and its result is compared against what CI
would report. That comparison is only valid if the two run the SAME database
suites. Three payment suites (07, 08_invoice, 42_paddle) were in ci.yml's
`database-tests` job but absent from the local runner's `db_specs`, so
`verify-local-ci.sh --with-db` printed "0 FAIL" while never executing them. A
local green that covers less than CI is worse than no local run: it is a green
that cannot be trusted.

What this checks
----------------
Every `tests/database/<spec>.sql` that ci.yml invokes must appear in
verify-local-ci.sh in one of two ways:

  * as a `db_specs` entry (it runs), or
  * as a `skipped "db:<spec>"` line (it is deliberately deferred, with a reason), or
  * as a suite the glob runner (`run_db_suites.sh`) executes, i.e. present on
    disk and not RETIRED, not an INSTRUMENT and not passed to `--exclude`.

An unaccounted-for suite fails the gate. Deliberate deferral is allowed and
visible; accidental omission is not.

Usage:
  python3 scripts/check_local_ci_parity.py
Exit 0 = parity, 1 = a suite CI runs is unaccounted for locally.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CI = ROOT / ".github" / "workflows" / "ci.yml"
LOCAL = ROOT / "scripts" / "verify-local-ci.sh"

# Any workflow that runs a database suite, not only ci.yml: a suite added to the
# chain-verification workflow must be accounted for locally too.
WORKFLOWS = [
    ROOT / ".github" / "workflows" / "ci.yml",
    ROOT / ".github" / "workflows" / "avenize-chain-verification.yml",
]

SUITE_RE = re.compile(r"tests/database/(\d+_[a-z0-9_]+)\.sql")


def ci_suites() -> dict[str, str]:
    """spec -> workflow filename that invokes it."""
    found: dict[str, str] = {}
    for wf in WORKFLOWS:
        if not wf.exists():
            continue
        for spec in SUITE_RE.findall(wf.read_text()):
            found.setdefault(spec, wf.name)
    return found


RUNNER = ROOT / "scripts" / "run_db_suites.sh"


def _bash_array(text: str, name: str) -> set[str]:
    m = re.search(rf"^{name}=\((.*?)\n\)", text, re.S | re.M)
    if not m:
        return set()
    return set(re.findall(r"([0-9]+_[a-z0-9_]+)", m.group(1)))


def runner_covered(local_text: str) -> set[str] | None:
    """Suites the glob runner executes, or None if it is not the local runner.

    `run_db_suites.sh` enumerates nothing: it runs every `tests/database/*.sql`
    on disk except RETIRED, INSTRUMENTS and any `--exclude <spec>` the caller
    passes. So the covered set is the glob minus those, read from the sources
    that actually define them rather than restated here.
    """
    if "run_db_suites.sh" not in local_text or not RUNNER.exists():
        return None
    runner = RUNNER.read_text()
    excluded = _bash_array(runner, "RETIRED") | _bash_array(runner, "INSTRUMENTS")
    # --exclude <spec> pairs on the verify-local-ci.sh command lines.
    excluded |= set(re.findall(r"--exclude\s+([0-9]+_[a-z0-9_]+)", local_text))
    on_disk = {p.stem for p in (ROOT / "tests" / "database").glob("*.sql")}
    return on_disk - excluded


def local_accounted() -> set[str]:
    """Suites the local runner runs OR explicitly defers with a reason."""
    text = LOCAL.read_text()
    accounted: set[str] = set()

    # db_specs entries: a bare `NN_name` token inside the array literal.
    array = re.search(r"db_specs=\((.*?)\n\s*\)", text, re.S)
    if array:
        accounted |= set(re.findall(r"^\s*(\d+_[a-z0-9_]+)\s*$", array.group(1), re.M))
    for block in re.findall(r"db_specs\+=\(\s*([^)]*)\)", text, re.S):
        accounted |= set(re.findall(r"(\d+_[a-z0-9_]+)", block))

    # Explicit deferrals: skipped "db:<spec>" "...reason..."
    for spec in re.findall(r'skipped\s+"db:(\d+_[a-z0-9_]+)"\s+"[^"]+"', text):
        accounted.add(spec)

    # Suites run outside db_specs (e.g. the focused 24_* regression).
    accounted |= set(re.findall(r'run_gate\s+"db:(\d+_[a-z0-9_]+)"', text))

    covered = runner_covered(text)
    if covered is not None:
        accounted |= covered
    return accounted


def main() -> int:
    ci = ci_suites()
    local = local_accounted()
    missing = {s: w for s, w in ci.items() if s not in local}

    print(f"ci.yml invokes {len(ci)} database suites; the local runner accounts for {len(local)}")
    if missing:
        print("\nlocal CI parity: FAIL")
        for spec, wf in sorted(missing.items()):
            print(f"  - {spec}.sql  (invoked by {wf}, unaccounted for in verify-local-ci.sh)")
        print("\nAdd each to db_specs, or add an explicit `skipped \"db:<spec>\" \"reason\"`.")
        print("A local green that covers less than CI cannot be compared to CI.")
        return 1

    deferred = sorted(re.findall(
        r'skipped\s+"db:(\d+_[a-z0-9_]+)"', LOCAL.read_text()))
    print("local CI parity: PASS")
    if deferred:
        print(f"  deliberately deferred ({len(deferred)}): {' '.join(deferred)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
