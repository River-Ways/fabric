#!/usr/bin/env python3
"""convergence_requirements.py — the single source of truth for migrations that
MUST appear in the reviewed production convergence set.

Why this module exists
----------------------
`plan_migration_convergence.py` and `governance/ordered_migrations.py` both
derive their migration set from the production drift reports (missing objects,
signature drift, column drift). That is correct for objects that are ABSENT.

It is blind to a different, more dangerous class: a security closure whose
target objects already EXIST in production under an INSECURE definition. The
object probe sees them present, the signature probe sees no drift, so no report
mentions them and the planner omits them — the security fix never ships and
nothing reports an error.

These migrations are therefore hard-required. They are added to the reviewed set
explicitly, the planner raises if one is missing from the tree, and the
validator independently re-checks that each is present in the reviewed set and
in the approved snapshot.

Adding a required migration here is a deliberate, reviewed act: it is the
mechanism by which a security closure that the drift probes cannot see becomes
undeployable-by-accident.
"""
from __future__ import annotations

# (filename, why it cannot be discovered from drift reports)
REQUIRED_SECURITY_MIGRATIONS: tuple[tuple[str, str], ...] = (
    (
        "zzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_surface_lockdown.sql",
        "C1 — re-declares booking_page_data and REVOKEs anon table access on "
        "clients/appointments/businesses/services/staff. The booking RPC exists "
        "in production, so it is never reported missing.",
    ),
    (
        "zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql",
        "C2 — cross-tenant BOLA/IDOR closure on 20 SECURITY DEFINER RPCs. The "
        "functions exist in production WITHOUT the ownership guard and with "
        "unchanged signatures, so neither the object probe nor the signature "
        "probe reports them.",
    ),
)

REQUIRED_SECURITY_MIGRATION_NAMES: tuple[str, ...] = tuple(
    name for name, _ in REQUIRED_SECURITY_MIGRATIONS
)
