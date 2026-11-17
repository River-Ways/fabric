-- A function contract is the complete overload set, not merely one matching overload.
-- Extra legacy overloads can make PostgREST named-argument resolution ambiguous.
create or replace function public.contract_function_status(p_name text, p_signatures jsonb)
returns text
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_live text[];
  v_expected text[];
begin
  select array_agg(
           public.contract_normalize_args(pg_get_function_identity_arguments(p.oid))
           order by public.contract_normalize_args(pg_get_function_identity_arguments(p.oid))
         )
    into v_live
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = p_name;

  if v_live is null then
    return 'missing';
  end if;

  -- Contracts without signatures intentionally assert existence only.
  if p_signatures is null or jsonb_array_length(p_signatures) = 0 then
    return 'healthy';
  end if;

  select array_agg(
           public.contract_normalize_args(value #>> '{}')
           order by public.contract_normalize_args(value #>> '{}')
         )
    into v_expected
    from jsonb_array_elements(p_signatures);

  -- Exact set equality detects both missing and unexpected legacy overloads.
  if v_live = v_expected then
    return 'healthy';
  end if;

  return 'drift';
end;
$$;

revoke all on function public.contract_function_status(text, jsonb) from public, anon;
grant execute on function public.contract_function_status(text, jsonb) to authenticated, service_role;
