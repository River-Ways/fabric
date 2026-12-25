-- ============================================================================
-- Ads Gate F-04 — settle_payment privilege closure
--
-- STATUS: PREPARED, NOT APPLIED.
--
-- `998_create_all_missing_tables.sql:847` runs
--   GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;
-- and sorts after every timestamped migration, so the revoke inside
-- 20261225200000_settle_payment_atomic.sql cannot be relied on. A REVOKE
-- survives only in a file that sorts after the blanket grant.
--
-- Settling a payment is the single most dangerous write in the product: it
-- grants paid access. It must be service_role only.
-- ============================================================================

do $closure$
begin
  -- Guarded on existence: a closure file that raises when its function is
  -- absent blocks a chain re-run or a rollback-then-reapply. Observed by
  -- executing this file standalone against the live database.
  if to_regprocedure('public.settle_payment(text,text,timestamptz,jsonb)') is null then
    raise notice 'settle_payment absent — nothing to close';
    return;
  end if;

  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.settle_payment(text, text, timestamptz, jsonb) from anon';
  end if;

  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.settle_payment(text, text, timestamptz, jsonb) from authenticated';
  end if;

  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.settle_payment(text, text, timestamptz, jsonb) to service_role';
  end if;
end
$closure$;

do $pub$
begin
  if to_regprocedure('public.settle_payment(text,text,timestamptz,jsonb)') is not null then
    execute 'revoke all on function public.settle_payment(text, text, timestamptz, jsonb) from public';
  end if;
end
$pub$;
