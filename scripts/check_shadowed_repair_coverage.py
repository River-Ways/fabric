#!/usr/bin/env python3
"""check_shadowed_repair_coverage.py — prevent silent loss of committed
shadowed-column repair coverage.

Background — measured, not assumed (2026-10-16)
-----------------------------------------------
`supabase/migrations/20261008200500_shadowed_column_repair.sql` repairs **330**
`ALTER TABLE ... ADD COLUMN IF NOT EXISTS` columns across 51 tables.
`scripts/generate_shadowed_column_repair.py --print` now reproduces only **259**
columns across 49 tables. So regenerating the committed file would **DELETE 71
repair columns**.

That risk is not theoretical: while building this guard, running the generator
WITHOUT `--print` silently rewrote the committed migration, deleting 272 lines
(330 -> 129 ADD COLUMN statements after the generator had partially run). The
file had to be restored with `git checkout`. This check exists because of that
observed failure.

Why a ratchet and not a generator comparison
--------------------------------------------
The generator has genuinely drifted behind the committed file. Failing whenever
`committed != generated` would block every change forever without naming the
concrete risk. The invariant that actually matters is:

    regenerating must never REMOVE a repair the committed file already has.

So the committed per-column set is recorded in a baseline and the check fails
only on SHRINKAGE (a deliberate ratchet, like the design-constitution gate). It
also reports the generator gap informationally, and refuses to treat generator
output as authoritative for the committed file.

Exit: 0 when the committed set still covers the baseline; 1 if any baseline
repair column is gone.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COMMITTED = ROOT / "supabase" / "migrations" / "20261008200500_shadowed_column_repair.sql"
BASELINE = ROOT / "scripts" / "shadowed_repair_coverage_baseline.json"

ADD_RE = re.compile(
    r"ALTER\s+TABLE\s+(?:public\.)?(\w+)\s+ADD\s+COLUMN\s+IF\s+NOT\s+EXISTS\s+(\w+)",
    re.IGNORECASE,
)


def extract(text: str) -> set[tuple[str, str]]:
    return {(t.lower(), c.lower()) for t, c in ADD_RE.findall(text)}


def generator_count() -> int | None:
    gen = ROOT / "scripts" / "generate_shadowed_column_repair.py"
    if not gen.exists():
        return None
    try:
        proc = subprocess.run(
            [sys.executable, str(gen), "--print"],
            capture_output=True, text=True, timeout=300,
        )
    except Exception:  # noqa: BLE001
        return None
    if proc.returncode != 0 or not proc.stdout.strip():
        return None
    return len(extract(proc.stdout))


def main() -> int:
    if not COMMITTED.exists():
        print(f"ERROR: committed repair migration missing: {COMMITTED.name}", file=sys.stderr)
        return 1
    committed = extract(COMMITTED.read_text(errors="ignore"))

    if "--write-baseline" in sys.argv:
        BASELINE.write_text(json.dumps(
            {"columns": sorted(f"{t}.{c}" for t, c in committed), "total": len(committed)},
            indent=2,
        ) + "\n")
        print(f"baseline written: {len(committed)} repair columns")
        return 0

    if not BASELINE.exists():
        print("ERROR: baseline missing; run with --write-baseline after review", file=sys.stderr)
        return 1
    baseline = json.loads(BASELINE.read_text())
    want = {tuple(x.split(".", 1)) for x in baseline.get("columns", [])}

    missing = want - committed
    gen = generator_count()

    print(f"baseline repair columns : {len(want)}")
    print(f"committed repair columns: {len(committed)}")
    if gen is not None:
        print(f"generator output columns: {gen}"
              f"{'  (BEHIND the committed file — do not regenerate blindly)' if gen < len(committed) else ''}")

    if missing:
        print(f"FAIL: {len(missing)} committed repair columns are GONE. Regenerating "
              "the file must never delete coverage.", file=sys.stderr)
        for t, c in sorted(missing)[:20]:
            print(f"  lost {t}.{c}", file=sys.stderr)
        return 1

    print("PASS: committed repair coverage is intact (no baseline column removed)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
