#!/usr/bin/env python3
"""Fail-closed audit for wildcard CORS in Supabase Edge Functions."""
from __future__ import annotations

import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FUNCTIONS = ROOT / "supabase" / "functions"
EXCLUDED = {"_shared"}


def tracked_files() -> list[Path]:
    raw = subprocess.check_output(["git", "ls-files", "supabase/functions"], cwd=ROOT, text=True)
    return [ROOT / p for p in raw.splitlines() if p.endswith(('.ts', '.tsx')) and not any(part in EXCLUDED for part in Path(p).parts)]


def main() -> int:
    failures: list[str] = []
    pattern = re.compile(r"Access-Control-Allow-Origin['\"]?\s*:\s*['\"]\*['\"]")
    for path in tracked_files():
        source = path.read_text(encoding="utf-8", errors="ignore")
        if pattern.search(source):
            failures.append(str(path.relative_to(ROOT)))
    if failures:
        print("SECURITY CORS AUDIT: FAIL")
        print("Wildcard Access-Control-Allow-Origin remains in:")
        for item in failures:
            print(f"- {item}")
        return 1
    print(f"SECURITY CORS AUDIT: PASS ({len(tracked_files())} edge files checked)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
