-- zzzzzzzzzzzzzzzzzzzzzzzzz_deny_all_table_privilege_closure.sql
--
-- Revokes the residual client privileges that 998_create_all_missing_tables.sql
-- silently re-grants on tables whose intended posture is deny-all.
--
-- ROOT CAUSE (the same ordering inversion the function-grant reconcile documents)
-- Migration filenames are applied in lexical order and '9' sorts after '2', so
-- 998_create_all_missing_tables.sql runs AFTER every dated migration. Line 839 is:
--
--     GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
--
-- Every earlier, deliberate REVOKE on a table is therefore reversed. For tables
-- that carry a membership policy this is harmless -- RLS is the control, and the
-- grant only means "the client may attempt the operation". For a table that is
-- RLS-enabled with NO policy it is a real contradiction: the table's stated
-- contract is "denies all direct client access", but the role holds arwd.
--
-- Measured on a fresh replay of the chain: 27 public tables are RLS-enabled and
-- effectively deny-all -- 21 with no policy at all and 6 whose only permissive
-- policy is `USING (false)`. platform_error_events is the clearest example: its
-- own migration documents "RLS denies all direct client access; only SECURITY
-- DEFINER RPCs read/write" and creates a `USING (false)` policy, yet the table
-- ships with `authenticated=arwd`.
--
-- WHY THIS IS NOT AN ACTIVE LEAK TODAY
-- A policy-less RLS table refuses every client row operation, so the grant alone
-- reads/writes nothing (verified: an authenticated caller sees zero rows). This
-- is a defence-in-depth defect, not an open door. It is closed anyway because the
-- documented contract and the actual grants must agree: the day someone adds a
-- policy that is narrower than the grant, or a helper runs as the client role,
-- the latent privilege becomes reachable.
--
-- WHY THE PREDICATE IS DYNAMIC
-- Enumerating the 27 tables by hand would be wrong the moment a 28th deny-all
-- table is added. The rule itself is the invariant: a table that is RLS-enabled
-- and has no permissive policy (either none at all, or only `USING (false)`)
-- must not grant client roles. Deriving the set from the catalog keeps the fix
-- correct for tables added later in the same chain.
--
-- WHY THIS IS SAFE
-- Every legitimate read or write of these tables goes through a SECURITY DEFINER
-- RPC, which executes as the table owner (postgres) and is unaffected by a
-- revoke against anon/authenticated. Verified before revoking: no frontend
-- `.from()` reference targets any of them, and no SECURITY INVOKER function in
-- the schema reads one. service_role keeps its privileges -- it bypasses RLS by
-- design and is used by cron jobs and Edge Functions.
--
-- This file sorts after every other z-prefixed migration (25 leading z's, one
-- more than the previous longest prefix), so nothing re-grants afterwards.

do $do$
declare
  v_table text;
  v_count int := 0;
begin
  for v_table in
    select c.relname
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind = 'r'
      and c.relrowsecurity
      and not exists (
        select 1 from pg_policy p
        where p.polrelid = c.oid
          and p.polpermissive
          and case p.polcmd
            when 'r' then
              coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
            when 'a' then
              coalesce(pg_get_expr(p.polwithcheck, p.polrelid), 'true') <> 'false'
            when 'w' then
              coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
              and coalesce(pg_get_expr(p.polwithcheck, p.polrelid), pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
            when 'd' then
              coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
            when '*' then
              coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
              or coalesce(pg_get_expr(p.polwithcheck, p.polrelid), pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
            else false
          end
      )
    order by c.relname
  loop
    execute format('revoke all on table public.%I from public, anon, authenticated', v_table);
    v_count := v_count + 1;
  end loop;

  raise notice 'deny-all table privilege closure: revoked client privileges on % table(s)', v_count;
end
$do$;

-- Self-assert: no RLS-enabled, deny-all public table may grant a client role.
do $do$
declare
  v_offender text;
begin
  select string_agg(c.relname, ', ')
  into v_offender
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public'
    and c.relkind = 'r'
    and c.relrowsecurity
    and not exists (
      select 1 from pg_policy p
      where p.polrelid = c.oid
        and p.polpermissive
        and case p.polcmd
          when 'r' then
            coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          when 'a' then
            coalesce(pg_get_expr(p.polwithcheck, p.polrelid), 'true') <> 'false'
          when 'w' then
            coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
            and coalesce(pg_get_expr(p.polwithcheck, p.polrelid), pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          when 'd' then
            coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          when '*' then
            coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
            or coalesce(pg_get_expr(p.polwithcheck, p.polrelid), pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          else false
        end
    )
    and (
      has_table_privilege('anon', c.oid, 'SELECT')
      or has_table_privilege('anon', c.oid, 'INSERT')
      or has_table_privilege('anon', c.oid, 'UPDATE')
      or has_table_privilege('anon', c.oid, 'DELETE')
      or has_table_privilege('authenticated', c.oid, 'SELECT')
      or has_table_privilege('authenticated', c.oid, 'INSERT')
      or has_table_privilege('authenticated', c.oid, 'UPDATE')
      or has_table_privilege('authenticated', c.oid, 'DELETE')
    );

  if v_offender is not null then
    raise exception 'deny-all tables still grant client privileges: %', v_offender;
  end if;
end
$do$;
