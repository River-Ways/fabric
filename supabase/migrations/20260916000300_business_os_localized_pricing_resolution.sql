insert into public.platform_country_pricing(country_code,plan_code,billing_cycle,currency_code,amount_minor,tax_inclusive,active,metadata)
select 'NG',p.plan_code,'monthly','NGN',p.founding_monthly_cents,false,p.is_sellable,jsonb_build_object('source','pricing_tiers','price_book','ng_founding') from public.pricing_tiers p
on conflict (country_code,plan_code,billing_cycle) do update set amount_minor=excluded.amount_minor,currency_code=excluded.currency_code,active=excluded.active,updated_at=now();
insert into public.platform_country_pricing(country_code,plan_code,billing_cycle,currency_code,amount_minor,tax_inclusive,active,metadata)
select 'NG',p.plan_code,'yearly','NGN',p.founding_yearly_cents,false,p.is_sellable,jsonb_build_object('source','pricing_tiers','price_book','ng_founding') from public.pricing_tiers p
on conflict (country_code,plan_code,billing_cycle) do update set amount_minor=excluded.amount_minor,currency_code=excluded.currency_code,active=excluded.active,updated_at=now();
insert into public.platform_country_pricing(country_code,plan_code,billing_cycle,currency_code,amount_minor,tax_inclusive,active,metadata)
select c.country_code,p.plan_code,'monthly','USD',p.usd_monthly_cents,false,p.is_sellable,jsonb_build_object('source','pricing_tiers','price_book','international_usd') from public.avenize_country_localizations c cross join public.pricing_tiers p where c.is_active=true and c.country_code <> 'NG' and p.usd_monthly_cents is not null
on conflict (country_code,plan_code,billing_cycle) do update set amount_minor=excluded.amount_minor,currency_code=excluded.currency_code,active=excluded.active,updated_at=now();
insert into public.platform_country_pricing(country_code,plan_code,billing_cycle,currency_code,amount_minor,tax_inclusive,active,metadata)
select c.country_code,p.plan_code,'yearly','USD',p.usd_yearly_cents,false,p.is_sellable,jsonb_build_object('source','pricing_tiers','price_book','international_usd') from public.avenize_country_localizations c cross join public.pricing_tiers p where c.is_active=true and c.country_code <> 'NG' and p.usd_yearly_cents is not null
on conflict (country_code,plan_code,billing_cycle) do update set amount_minor=excluded.amount_minor,currency_code=excluded.currency_code,active=excluded.active,updated_at=now();

create or replace function public.get_context_pricing(p_business_id uuid,p_billing_cycle text default 'monthly')
returns jsonb language plpgsql security definer set search_path=public,extensions,pg_temp as $$
declare v_context jsonb; v_country text; v_cycle text:=lower(coalesce(p_billing_cycle,'monthly')); v_result jsonb; begin
  if v_cycle not in ('monthly','yearly') then raise exception 'Invalid billing cycle'; end if;
  v_context:=public.resolve_business_context(p_business_id); v_country:=v_context->>'country_code';
  select coalesce(jsonb_agg(jsonb_build_object('plan_code',plan_code,'currency_code',currency_code,'amount_minor',amount_minor,'tax_inclusive',tax_inclusive) order by plan_code),'[]'::jsonb) into v_result from public.platform_country_pricing where country_code=v_country and billing_cycle=v_cycle and active=true;
  return jsonb_build_object('country_code',v_country,'pricing_region',v_context->>'pricing_region','currency_code',coalesce(v_context->>'currency_code',(select currency_code from public.platform_country_pricing where country_code=v_country and billing_cycle=v_cycle and active=true limit 1)),'billing_cycle',v_cycle,'plans',v_result);
end; $$;
revoke all on function public.get_context_pricing(uuid,text) from public;
grant execute on function public.get_context_pricing(uuid,text) to authenticated;
