revoke all on function public.set_business_country(uuid,text,text) from public;
revoke all on function public.resolve_business_context(uuid) from public;
grant execute on function public.set_business_country(uuid,text,text) to authenticated;
grant execute on function public.resolve_business_context(uuid) to authenticated;

create or replace function public.resolve_business_context(p_business_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_country text;
  v_source text;
  v_row public.avenize_country_localizations%rowtype;
  v_business public.businesses%rowtype;
  v_locale public.user_locale%rowtype;
  v_billing_country text;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  select b.* into v_business from public.businesses b
  where b.id=p_business_id
    and exists (select 1 from public.staff s where s.business_id=b.id and s.user_id=v_user and coalesce(s.is_active,s.active,true));
  if not found then raise exception 'Business access denied'; end if;

  v_country := upper(nullif(trim(v_business.operating_country_code),''));
  v_source := coalesce(nullif(v_business.country_source,''), 'business_profile');

  if v_country is null then
    select ul.* into v_locale from public.user_locale ul where ul.user_id=v_user limit 1;
    if v_locale.country_confirmed and v_locale.country_code is not null then
      v_country := upper(v_locale.country_code); v_source := 'user_selected';
    end if;
  end if;

  if v_country is null then
    select bs.billing_country_code into v_billing_country
    from public.business_subscriptions bs
    where bs.business_id=p_business_id and bs.billing_country_code is not null
    order by bs.updated_at desc nulls last limit 1;
    if v_billing_country is not null then
      v_country := upper(v_billing_country); v_source := 'billing';
    end if;
  end if;

  if v_country is null then
    if v_locale.detected_country_code is not null then
      v_country := upper(v_locale.detected_country_code); v_source := 'ip';
    end if;
  end if;

  if v_country is null then v_country := 'NG'; v_source := 'global_default'; end if;
  select * into v_row from public.avenize_country_localizations where upper(country_code)=v_country and is_active=true limit 1;
  if not found then
    select * into v_row from public.avenize_country_localizations where upper(country_code)='NG' and is_active=true limit 1;
    v_country := v_row.country_code; v_source := 'global_default';
  end if;

  return jsonb_build_object(
    'business_id', p_business_id,
    'country_code', v_country,
    'country_name', v_row.country_name,
    'country_source', v_source,
    'currency_code', coalesce(v_business.base_currency,v_row.currency_code),
    'locale', coalesce(v_business.locale,v_row.default_locale,'en'),
    'timezone', coalesce(v_business.timezone,v_row.default_timezone,'UTC'),
    'pricing_region', coalesce(v_row.pricing_region,'INTL'),
    'policy_region', coalesce(v_row.policy_region,v_country),
    'feature_region', coalesce(v_row.feature_region,v_country),
    'tax_engine_key', v_row.tax_engine_key,
    'payroll_engine_key', v_row.payroll_engine_key,
    'payment_engine_key', v_row.payment_engine_key,
    'banking_engine_key', v_row.banking_engine_key,
    'fiscal_year_start_month', coalesce(v_row.fiscal_year_start_month,1),
    'workweek_days', coalesce(v_row.workweek_days,array[1,2,3,4,5]),
    'holiday_calendar_key', coalesce(v_row.holiday_calendar_key, lower(v_country)||'_public_holidays'),
    'measurement_system', coalesce(v_row.measurement_system,'metric')
  );
end;
$$;

revoke all on function public.resolve_business_context(uuid) from public;
grant execute on function public.resolve_business_context(uuid) to authenticated;
