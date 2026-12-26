# Live production RLS inventory — 2026-12-26

## Result

A read-only catalog inspection of the live Supabase project `kgsgqvatyleetyquffya` found:

- 540/540 public tables have row-level security enabled.
- 0 public tables without RLS have grants to `anon` or `authenticated`.
- 8/8 public views use `security_invoker`.
- 1,290 RLS policies cover 539 tables; no policy has both its `USING` and `WITH CHECK` expressions absent.
- `security_audit_log` has RLS enabled, no client policies, and no `anon`/`authenticated` grants (closed by default).
- 323 `SECURITY DEFINER` functions are executable by an application role; all 323 have an explicit `search_path` configuration. None were found without one.
- The 34 tables with an `anon` policy include 28 explicit deny policies and six narrowly scoped public surfaces: active subprocessors, job application insertion, scoped lead submission, public legal documents, guest self-read by meeting token, and public pricing tiers.

## Interpretation and limits

This evidence upgrades the narrow control “RLS is enabled” from a generic warning to a verified pass for the observed schema snapshot. It does **not** certify tenant isolation or every function's authorization logic. The separate launch controls for two-tenant adversarial tests, route/RPC identity checks, storage/export isolation, mass-assignment prevention, authentication abuse throttling, and bot protection remain open.

436 RLS-enabled tables do not set `FORCE ROW LEVEL SECURITY`. That is not, by itself, a client bypass: the inventory found no table without RLS that is granted to application roles. Function owners and service roles remain privileged and must be controlled through the separate function authorization review.

## Reproduction

The inventory used read-only queries against PostgreSQL catalogs:

1. `pg_class` / `pg_namespace` for public tables, views, RLS and `security_invoker` options.
2. `has_table_privilege('anon', ...)` and `has_table_privilege('authenticated', ...)` to identify grants on tables without RLS.
3. `pg_policies` for policy coverage and expression presence.
4. `pg_proc`, `prosecdef`, `proconfig`, and `has_function_privilege` for application-executable `SECURITY DEFINER` functions and fixed search paths.

The machine-readable counts are in `security/live-production-inventory-20261226.json`. The launch audit accepts this snapshot for seven days only and falls back to WARN when it is stale or fails a required criterion. No customer records were read or changed.
