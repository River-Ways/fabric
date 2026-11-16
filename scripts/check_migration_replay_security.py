#!/usr/bin/env python3
"""Replay migrations against the already-built disposable CI database.

Legacy migration failures are recorded, not silently treated as a clean replay.
The caller must run the post-replay security regression SQL afterwards.
This script must only target a disposable CI/local database, never production.
"""
from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"


def main() -> int:
    if os.environ.get("AVENIZE_ALLOW_DISPOSABLE_REPLAY") != "1":
        print("BLOCKED: set AVENIZE_ALLOW_DISPOSABLE_REPLAY=1 only for a disposable database", file=sys.stderr)
        return 2
    if not os.environ.get("PGHOST"):
        print("BLOCKED: set PGHOST for the disposable database", file=sys.stderr)
        return 2

    files = sorted(MIGRATIONS.glob("*.sql"))
    if not files:
        print("FAIL: no migration files found", file=sys.stderr)
        return 1

    failures: list[tuple[str, str]] = []
    for path in files:
        result = subprocess.run(
            ["psql", "-v", "ON_ERROR_STOP=1", "-q", "-f", str(path)],
            capture_output=True,
            text=True,
        )
        if result.returncode:
            output = (result.stderr or result.stdout or "").strip()
            first_error = next(
                (line.strip() for line in output.splitlines() if "ERROR:" in line),
                output.splitlines()[0] if output.splitlines() else "unknown error",
            )
            failures.append((path.name, first_error))

    print(f"Replayed {len(files)} migrations; {len(failures)} legacy migration execution failure(s).")
    for name, error in failures:
        print(f"  REPLAY-ERROR {name}: {error}")
    print("Run tests/database/45_user_xp_replay_lockdown.sql next; replay errors are not a security PASS.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
