#!/usr/bin/env python3
"""Fail closed when SQL migration files are placed outside the canonical ledger."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
misplaced = sorted(path.name for path in ROOT.glob("*.sql"))
if misplaced:
    print("ERROR: SQL migration files must live under supabase/migrations/:")
    for name in misplaced:
        print(f"  - {name}")
    sys.exit(1)

print("PASS: no root-level SQL files can be mistaken for unapplied migrations.")
