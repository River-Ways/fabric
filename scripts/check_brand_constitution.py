#!/usr/bin/env python3
"""Compatibility entry point for the single Avenize constitution gate."""
from __future__ import annotations
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
result = subprocess.run(
    ["node", "scripts/check-avenize-constitution.mjs"],
    cwd=root,
    check=False,
)
sys.exit(result.returncode)
