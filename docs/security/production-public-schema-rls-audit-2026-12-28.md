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
