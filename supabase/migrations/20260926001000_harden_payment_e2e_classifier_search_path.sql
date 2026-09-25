-- Harden the immutable payment E2E classifier against search_path manipulation.
-- The function only uses built-in SQL/JSON operators, so pg_catalog is sufficient.
create or replace function public.payment_is_e2e_test(p_metadata jsonb)
returns boolean
language sql
immutable
set search_path = pg_catalog
as $$
  select
    coalesce(p_metadata->>'test', '') in ('true', 't')
    or coalesce(p_metadata->>'is_test', '') in ('true', 't')
    or coalesce(p_metadata->>'source', '') = 'production_e2e'
    or lower(coalesce(p_metadata->>'payer_email', p_metadata->>'customer_email', ''))
         ~ '@([a-z0-9-]+\\.)*example\\.(com|org|net)$'
$$;

comment on function public.payment_is_e2e_test(jsonb) is
  'Evidence-based classifier for automated test/E2E payment rows: explicit test flag, production_e2e source, or a reserved example.com payer identity. Never infers test status from behaviour.';
