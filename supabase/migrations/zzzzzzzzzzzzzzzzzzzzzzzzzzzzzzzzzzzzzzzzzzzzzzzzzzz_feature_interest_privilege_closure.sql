-- 998_create_all_missing_tables.sql sorts AFTER every dated migration ('9' > '2')
-- and grants SELECT, INSERT, UPDATE, DELETE on every public table to
-- authenticated. That reverses the privilege contract declared in
-- 20261219090000_feature_interest.sql: interest must be written only through
-- register_feature_interest(), which verifies business membership and derives
-- user_id from auth.uid() instead of accepting either from a client.
--
-- This file sorts after 998 and after every other z-prefixed closure, so the
-- contract holds on a full replay rather than only on a partial one. It is
-- guarded so applying it against a database that has not run the feature
-- migration is a no-op instead of an error.
--
-- Defence in depth: even if a future migration restores the table grants, the
-- table has no INSERT/UPDATE/DELETE policy, so RLS still refuses every direct
-- client write. The revoke below removes the attempt, not the protection.

do $do$
begin
  if to_regclass('public.feature_interest') is not null then
    execute 'revoke insert, update, delete on public.feature_interest from public, anon, authenticated';
    execute 'grant select on public.feature_interest to authenticated';
  end if;

  -- Current signature (business-scoped).
  if to_regprocedure('public.register_feature_interest(text,text,uuid)') is not null then
    execute 'revoke all on function public.register_feature_interest(text,text,uuid) from public, anon';
    execute 'grant execute on function public.register_feature_interest(text,text,uuid) to authenticated';
  end if;

  if to_regprocedure('public.my_feature_interest(uuid)') is not null then
    execute 'revoke all on function public.my_feature_interest(uuid) from public, anon';
    execute 'grant execute on function public.my_feature_interest(uuid) to authenticated';
  end if;

  -- Superseded signatures, in case this file runs against a database that
  -- applied an earlier revision of the feature migration.
  if to_regprocedure('public.register_feature_interest(text,text)') is not null then
    execute 'revoke all on function public.register_feature_interest(text,text) from public, anon, authenticated';
  end if;

  if to_regprocedure('public.my_feature_interest()') is not null then
    execute 'revoke all on function public.my_feature_interest() from public, anon, authenticated';
  end if;
end
$do$;
