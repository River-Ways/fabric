# Production public-schema RLS and anonymous-grant snapshot

**Captured:** 2026-12-28  
**Scope:** read-only catalog inspection of the production Supabase project  
**Status:** metadata snapshot only; not a tenant-isolation certification

## Result

| Measure | Result |
|---|---:|
| Public base tables inspected | 540 |
| Tables with RLS enabled | 540 |
| Tables with RLS disabled | 0 |
| Tables with at least one anonymous table privilege | 4 |

All 540 public base tables had row-level security enabled. Four tables still had direct privileges granted to the `anon` role (directly or through `PUBLIC`):

| Table | SELECT | INSERT | UPDATE | DELETE |
|---|---:|---:|---:|---:|
| `appointments` | Yes | No | No | No |
| `businesses` | Yes | Yes | No | Yes |
| `services` | Yes | No | No | No |
| `user_xp` | Yes | Yes | Yes | Yes |

The inspected policies constrained the booking tables through `get_current_staff()`, and `user_xp` through `user_id = auth.uid()`. Those predicates are expected to deny anonymous row access, but the table grants were broader than necessary and should not rely on RLS as the only barrier.

## Views and RPC execution surface

| Measure | Result |
|---|---:|
| Public views inspected | 8 |
| Views configured with `security_invoker=true` | 8 |
| Views without invoker security | 0 |
| Views selectable by `anon` | 0 |
| Public-schema functions inspected | 665 |
| Functions executable by `anon` | 57 |
| Of those, `SECURITY DEFINER` functions | 14 |

The 14 existing anonymous `SECURITY DEFINER` endpoints are limited to invitation/portal-token flows, signature and quote-token flows, SSO provider discovery, currency conversion, and public pricing/country catalogs. The other 43 anonymous-executable functions were not part of that public endpoint set and inherited execution through PostgreSQL's default `PUBLIC` grant.

Migration `20261228250000_public_rpc_execute_allowlist.sql` removes anonymous and `PUBLIC` execution from the previously exposed function set, restores authenticated/service-role execution, and leaves an explicit 17-function anonymous allowlist: the 14 existing public endpoints plus the three narrow booking RPCs. A database test asserts that no unapproved public RPC remains anonymously executable.

## Repository remediation

Migration `20261228240000_public_anon_privilege_hardening.sql` is proposed to:

- Revoke all table privileges from `anon` and `PUBLIC` on businesses, services, staff, appointments, clients and user_xp.
- Scope the businesses, services and appointments membership policies to `authenticated`.
- Remove duplicate `PUBLIC` policies from `user_xp`, retaining its authenticated owner policy.
- Add a fresh-database regression test requiring RLS on every public base table and zero anonymous table grants.

**The migration has not been applied to production.** It must pass the fresh migration chain and database assertions before release review.

## Limitations

This query establishes RLS flags and effective table privileges, not whether every policy correctly isolates two tenants, whether every view uses invoker security, or whether every RPC enforces business membership. Those remain separate certification requirements.

## Reproduction query

```sql
WITH t AS (
  SELECT c.oid, c.relname, c.relrowsecurity,
    has_table_privilege('anon', c.oid, 'SELECT') AS s,
    has_table_privilege('anon', c.oid, 'INSERT') AS i,
    has_table_privilege('anon', c.oid, 'UPDATE') AS u,
    has_table_privilege('anon', c.oid, 'DELETE') AS d
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
)
SELECT
  count(*) AS public_base_tables,
  count(*) FILTER (WHERE relrowsecurity) AS rls_enabled_tables,
  count(*) FILTER (WHERE NOT relrowsecurity) AS rls_disabled_tables,
  count(*) FILTER (WHERE s OR i OR u OR d) AS tables_with_anon_privileges
FROM t;
```
