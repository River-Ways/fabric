-- ============================================================================
-- Ads Gate F-02 — conversion claim privilege closure
--
-- STATUS: PREPARED, NOT APPLIED.
--
-- WHY THIS FILE EXISTS SEPARATELY
--   `998_create_all_missing_tables.sql:847` runs
--     GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;
--   It sorts AFTER every timestamped migration, so a REVOKE written in
--   20261225190000_conversion_identity.sql cannot be relied on: any later
--   blanket grant re-opens what that file closed. This is the same defect class
--   that let an outsider call `supersede_abandoned_attendance_sessions`
--   (Session 64) and `link_entities` (Session 33).
--
--   A REVOKE survives only in a file that sorts after the blanket grant. This
--   file sorts last, so it wins.
--
-- WHAT IT ASSERTS
--   `claim_purchase_conversion` — the only writer of conversion identity — is
--   executable by `service_role` and by nobody a browser can reach. The
--   reconciliation read stays available to `authenticated` because it is
--   membership-guarded internally.
-- ============================================================================

do $closure$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from anon';
  end if;

  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from authenticated';
    execute 'revoke all on table public.conversion_claims from authenticated';
  end if;

  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) to service_role';
    execute 'grant select, insert on table public.conversion_claims to service_role';
  end if;
end
$closure$;

revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from public;

-- The table must stay deny-all for browser sessions even if a future migration
-- grants broadly. RLS is the backstop; this re-asserts the policy body.
do $policy$
begin
  if exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname = 'conversion_claims'
  ) then
    execute 'drop policy if exists conversion_claims_no_client on public.conversion_claims';
    execute 'create policy conversion_claims_no_client on public.conversion_claims for all to authenticated using (false) with check (false)';
  end if;
end
$policy$;
