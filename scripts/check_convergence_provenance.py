#!/usr/bin/env python3
"""Validate that an approved convergence set is pinned to complete live-probe reports."""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

from convergence_provenance import ProvenanceError, validate_approved_provenance

ROOT = Path(os.environ.get("REPO_ROOT", str(Path(__file__).resolve().parent.parent))).resolve()
APPROVED = Path(os.environ.get("APPROVED_FILE", str(ROOT / "supabase" / "contract" / "convergence_plan.approved.json")))


def main() -> int:
    try:
        approved = json.loads(APPROVED.read_text(encoding="utf-8"))
        if not isinstance(approved, dict):
            raise ProvenanceError("approved snapshot must be a JSON object")
        validate_approved_provenance(approved, ROOT)
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: approved convergence snapshot unreadable: {exc}", file=sys.stderr)
        return 11
    except ProvenanceError as exc:
        print(f"ERROR: convergence provenance failed closed: {exc}", file=sys.stderr)
        return 11
    print("PASS: approved convergence set is pinned to complete, non-placeholder probe reports")
    return 0


if __name__ == "__main__":
    sys.exit(main())
