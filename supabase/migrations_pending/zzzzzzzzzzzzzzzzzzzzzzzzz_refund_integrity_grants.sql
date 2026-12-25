-- ============================================================================
-- Ads Gate F-03 — refund privilege closure
--
-- STATUS: PREPARED, NOT APPLIED.
--
-- `998_create_all_missing_tables.sql:847` grants EXECUTE on every public
-- function to `authenticated` and sorts after every timestamped migration, so a
-- REVOKE inside 20261225210000_refund_integrity.sql cannot be relied on.
--
-- Refunding a payment revokes paid access. It must be service_role only, and the
-- refund ledger must never be readable from a browser session.
-- ============================================================================

do $closure$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from anon';
  end if;

  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from authenticated';
    execute 'revoke all on table public.payment_refund_events from authenticated';
  end if;

  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) to service_role';
    execute 'grant select, insert, update on table public.payment_refund_events to service_role';
  end if;

  if exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname = 'payment_refund_events'
  ) then
    execute 'drop policy if exists payment_refund_events_no_client on public.payment_refund_events';
    execute 'create policy payment_refund_events_no_client on public.payment_refund_events for all to authenticated using (false) with check (false)';
  end if;
end
$closure$;

revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from public;
