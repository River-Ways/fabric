create or replace function public.get_public_regional_pricing(
  p_country_code text default 'NG',
  p_billing_cycle text default 'yearly'
)
returns jsonb
language plpgsql
security definer
set search_path=public,extensions,pg_temp
as $$
declare
  v_country text := upper(nullif(trim(p_country_code),''));
  v_cycle text := lower(coalesce(p_billing_cycle,'yearly'));
  v_currency text;
  v_pricing_region text;
  v_plans jsonb;
begin
  if v_cycle not in ('monthly','yearly') then raise exception 'Invalid billing cycle'; end if;
  if v_country is null or not exists (select 1 from public.avenize_country_localizations where country_code=v_country and is_active=true) then
    v_country := 'NG';
  end if;
  select coalesce(max(currency_code), 'USD'), coalesce(max(pricing_region), 'INTL')
    into v_currency, v_pricing_region
  from public.platform_country_pricing p
  left join public.avenize_country_localizations c on c.country_code=p.country_code
  where p.country_code=v_country and p.billing_cycle=v_cycle and p.active=true;
  select coalesce(jsonb_agg(jsonb_build_object(
    'plan_code',plan_code,
    'currency_code',currency_code,
    'amount_minor',amount_minor,
    'tax_inclusive',tax_inclusive
  ) order by plan_code),'[]'::jsonb)
    into v_plans
  from public.platform_country_pricing
  where country_code=v_country and billing_cycle=v_cycle and active=true;
  return jsonb_build_object('country_code',v_country,'pricing_region',v_pricing_region,'currency_code',v_currency,'billing_cycle',v_cycle,'plans',v_plans);
end;
$$;

revoke all on function public.get_public_regional_pricing(text,text) from public;
grant execute on function public.get_public_regional_pricing(text,text) to anon,authenticated;

create or replace function public.get_public_country_options()
returns jsonb
language sql
security definer
set search_path=public,extensions,pg_temp
as $$
  select coalesce(jsonb_agg(jsonb_build_object('country_code',country_code,'country_name',country_name,'currency_code',currency_code) order by country_name),'[]'::jsonb)
  from public.avenize_country_localizations
  where is_active=true;
$$;

revoke all on function public.get_public_country_options() from public;
grant execute on function public.get_public_country_options() to anon,authenticated;
