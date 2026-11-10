# Live SECURITY DEFINER grant-surface audit

`scripts/security/audit-live-grant-surface.mjs` measures the one surface that
row-level security cannot protect: **SECURITY DEFINER functions a client role
can execute**. Such a function runs with the definer's rights and bypasses RLS,
so it is only safe if its body authorizes the caller itself.

## What it does

For every `public` SECURITY DEFINER function callable by `anon` or
`authenticated`, it reads the live body and classifies it:

- **guarded** — the body references an authorization predicate
  (`assert_business_access`, `is_business_member`, `get_current_staff`,
  `auth.uid()`, `_governance_guard` / `is_riverways_admin`,
  `is_platform_admin`, a JWT claim check).
- **public (by design)** — token-gated portals, the pre-auth rate-limit
  protocol, the API-key verifier, guest meeting joins, and public pricing /
  currency catalogs. Each is named in `PUBLIC_BY_DESIGN` with a reason.
- **suspect** — client-callable, SECURITY DEFINER, and neither. These are the
  over-granted surface and must be triaged.

The classification is a heuristic. A `suspect` row is a candidate, not a
confirmed exploit; confirming one requires tracing the body against a synthetic
tenant (see `tests/database/32_tenant_rpc_authorization.sql` and
`tests/database/46_resource_ownership_authorization.sql`).

## Usage

```bash
node scripts/security/audit-live-grant-surface.mjs           # uses $SUPABASE_DB_URL
node scripts/security/audit-live-grant-surface.mjs --json     # machine output
node scripts/security/audit-live-grant-surface.mjs --strict   # exit 1 if any suspect
```

Without a reachable database it reports `SKIPPED` and exits 0, so it can sit in
a gate that may run offline.

## Result (2026-11-09, live database)

| Verdict | Count |
|---|---|
| guarded | 300 |
| public (by design) | 24 |
| suspect | 0 |
| **total client-callable** | **324** |

Every client-callable SECURITY DEFINER function either authorizes its own
caller or is a documented public surface. No client-callable function reads or
writes tenant data without a guard.

## Lesson

The first run of this script reported 37 suspects. Two pattern defects produced
them, both fixed before the count was trusted:

1. The interpolated guard regex carried surrounding spaces, so
   `public.assert_business_access` (preceded by a dot) never matched — 13
   genuinely guarded functions were reported as suspects.
2. The governance RPCs are guarded through a helper (`_governance_guard`, which
   resolves to `is_riverways_admin()`), not a named predicate, so the pattern
   missed them.

The remaining six were public pricing / currency catalogs reading only
platform-global reference tables. A heuristic count is a candidate generator;
read the body before calling anything a finding.
