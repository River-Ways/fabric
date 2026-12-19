-- Keeps the public-form rate limiter internal.
--
-- 998_create_all_missing_tables.sql runs AFTER every dated migration ('9' sorts
-- after '2') and executes GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO
-- authenticated, which reverses the revoke in 20261218120000_public_lead_intake.
-- A client that can call the limiter directly can spend another address's
-- budget, so the revoke is re-asserted here, after the blanket grant.
--
-- Only submit_public_lead() calls it, and that runs as the function owner, so
-- nothing legitimate loses access. service_role keeps EXECUTE for operations.

do $do$
begin
  execute 'revoke all on function public.consume_public_form_rate_limit(text, text, integer, integer, integer) from public';
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.consume_public_form_rate_limit(text, text, integer, integer, integer) from anon';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.consume_public_form_rate_limit(text, text, integer, integer, integer) from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.consume_public_form_rate_limit(text, text, integer, integer, integer) to service_role';
  end if;
end
$do$;
