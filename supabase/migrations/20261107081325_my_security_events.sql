-- Source/ledger sync for the production-applied own-account security event reader.
-- The schema_migrations version 20261107081325 is already present in the
-- production database. The later zzzc migration intentionally reasserts the
-- same definition after zzz_auth_protocol_repair and zzzb lockdown.
-- Own-account security activity.
--
-- The Security settings page has an "Activity Log" tab described as "Recent
-- actions on your account". It read audit_logs, which has two defects as the
-- source for that panel:
--
--   1. Its RLS is owner/admin only. An ordinary employee — exactly the person
--      most likely to want "was my account accessed?" — gets zero rows and sees
--      a permanent "No activity recorded yet" empty state.
--   2. It never receives authentication events. login_failed is written to
--      security_audit_log, not audit_logs, so the tab cannot show the one event
--      class the panel's own subtitle promises.
--
-- This RPC is the canonical read for "my own security events". It is scoped to
-- the caller's own user_id, so it exposes nothing about another member's
-- account, and it reads the table the auth events actually land in.
--
-- Deliberately NOT added: a client RLS SELECT policy on security_audit_log.
-- zzzb_security_tables_lockdown revoked ALL on that table from anon and
-- authenticated, and it must stay revoked — the table also holds pre-auth
-- events (failed logins for addresses that may belong to nobody) which no
-- client policy can scope safely. SECURITY DEFINER is the only correct access
-- path, and it pins the predicate to auth.uid().
--
-- NAMING: this file is named zzzc_ so it sorts AFTER zzz_auth_protocol_repair
-- (which creates security_audit_log) and AFTER zzzb_security_tables_lockdown
-- (which revokes it). A timestamped name sorts before both: the table would not
-- exist yet, and Postgres validates a SQL-language function body at CREATE
-- time, so a fresh migration chain would fail with
-- `relation "public.security_audit_log" does not exist`.

create or replace function public.my_security_events(
  p_limit integer default 50
) returns table (
  id uuid,
  event_type text,
  success boolean,
  created_at timestamptz,
  metadata jsonb
)
language sql
security definer
set search_path = ''
stable
as $$
  select
    e.id,
    e.event_type,
    coalesce(e.success, true),
    e.created_at,
    coalesce(e.metadata, '{}'::jsonb)
  from public.security_audit_log e
  where e.user_id = (select auth.uid())
  order by e.created_at desc
  limit greatest(1, least(coalesce(p_limit, 50), 200));
$$;

revoke all on function public.my_security_events(integer) from public, anon;
grant execute on function public.my_security_events(integer) to authenticated;

notify pgrst, 'reload schema';
