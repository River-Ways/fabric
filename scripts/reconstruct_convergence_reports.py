#!/usr/bin/env python3
"""reconstruct_convergence_reports.py - RETIRED. Refuses by design.

This script used to rebuild `verification_report.json` from the committed
`convergence_plan.json`, which produced a circular chain:

    plan -> report -> plan

A plan regenerated from a report reconstructed out of that same plan is
consistent with itself and proves nothing about the live database. That is the
provenance defect tracked as issue #614, and this script was its mechanism.

It is kept (rather than deleted) so that any caller still invoking it gets an
explicit, loud refusal with the correct exit code instead of a silent no-op, and
so the history of why it is wrong stays in the tree.

The supported path is:

    python3 scripts/capture_probe_artifact.py   # live, read-only, commits evidence
    python3 scripts/plan_migration_convergence.py
    python3 scripts/approve_convergence_plan.py
"""
from __future__ import annotations

import sys

# Distinct from the planner's provenance codes so a caller can tell "you invoked
# the retired path" from "your evidence is missing or stale".
EXIT_RETIRED = 20

MESSAGE = """\
REFUSED: reconstruct_convergence_reports.py is retired (issue #614).

It rebuilt the probe report from the convergence plan, which is a circular
derivation (plan -> report -> plan). Evidence must flow one way only:

    live probe -> committed probe artifact -> plan -> approval

To produce trustworthy evidence for a candidate:

    eval "$(node scripts/lib/live-bundle-env.mjs)"
    python3 scripts/capture_probe_artifact.py

That writes supabase/contract/probe_artifact.json, which is committed, carries
the SHA-256 of its own payload, and binds to the candidate tree. Planning then
reads it directly and refuses without it.
"""


def main() -> int:
    print(MESSAGE, file=sys.stderr)
    return EXIT_RETIRED


if __name__ == "__main__":
    raise SystemExit(main())
