-- Avenize global localization + regional business context foundation.
-- Extends the existing country-localization tables rather than creating a parallel country system.

alter table public.avenize_country_localizations
  add column if not exists region_code text,
  add column if not exists pricing_region text,
  add column if not exists policy_region text,
  add column if not exists feature_region text,
  add column if not exists default_locale text,
  add column if not exists default_timezone text,
  add column if not exists fiscal_year_start_month smallint,
  add column if not exists workweek_days smallint[],
  add column if not exists holiday_calendar_key text,
  add column if not exists measurement_system text default 'metric';

alter table public.businesses
  add column if not exists operating_country_code text,
  add column if not exists legal_country_code text,
  add column if not exists billing_country_code text,
  add column if not exists locale text,
  add column if not exists timezone text,
  add column if not exists country_source text,
  add column if not exists country_confirmed_at timestamptz;

alter table public.business_subscriptions
  add column if not exists billing_country_code text;

alter table public.user_locale
  add column if not exists country_code text,
  add column if not exists detected_country_code text,
  add column if not exists country_source text,
  add column if not exists country_confirmed boolean not null default false,
  add column if not exists locale_source text;

create table if not exists public.platform_country_features (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.avenize_country_localizations(country_code) on delete cascade,
  feature_key text not null,
  availability text not null check (availability in ('enabled','restricted','unavailable')),
  reason text,
  metadata jsonb not null default '{}'::jsonb,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(country_code, feature_key)
);

create table if not exists public.platform_country_policies (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.avenize_country_localizations(country_code) on delete cascade,
  policy_key text not null,
  policy_version text not null,
  status text not null default 'active' check (status in ('draft','active','retired')),
  required boolean not null default false,
  content_reference text,
  metadata jsonb not null default '{}'::jsonb,
  effective_at timestamptz,
  retired_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(country_code, policy_key, policy_version)
);

create table if not exists public.platform_country_pricing (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.avenize_country_localizations(country_code) on delete cascade,
  plan_code text not null,
  billing_cycle text not null check (billing_cycle in ('monthly','yearly')),
  currency_code text not null,
  amount_minor bigint not null check (amount_minor >= 0),
  tax_inclusive boolean not null default false,
  active boolean not null default true,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(country_code, plan_code, billing_cycle)
);

alter table public.platform_country_features enable row level security;
alter table public.platform_country_policies enable row level security;
alter table public.platform_country_pricing enable row level security;

create policy "platform country features readable by authenticated users"
  on public.platform_country_features for select to authenticated using (active = true);
create policy "platform country policies readable by authenticated users"
  on public.platform_country_policies for select to authenticated using (status = 'active');
create policy "platform country pricing readable by authenticated users"
  on public.platform_country_pricing for select to authenticated using (active = true);

grant select on public.platform_country_features to authenticated;
grant select on public.platform_country_policies to authenticated;
grant select on public.platform_country_pricing to authenticated;

create index if not exists idx_platform_country_features_country on public.platform_country_features(country_code);
create index if not exists idx_platform_country_policies_country on public.platform_country_policies(country_code);
create index if not exists idx_platform_country_pricing_country_plan on public.platform_country_pricing(country_code, plan_code, billing_cycle);

update public.avenize_country_localizations set
  region_code = case country_code when 'NG' then 'AF' when 'GH' then 'AF' when 'KE' then 'AF' when 'RW' then 'AF' when 'TZ' then 'AF' when 'UG' then 'AF' when 'ZA' then 'AF' when 'EG' then 'AF' end,
  pricing_region = case country_code when 'NG' then 'NG' else 'INTL' end,
  policy_region = country_code,
  feature_region = country_code,
  default_locale = case country_code when 'NG' then 'en-NG' when 'GH' then 'en-GH' when 'KE' then 'en-KE' when 'RW' then 'en-RW' when 'TZ' then 'en-TZ' when 'UG' then 'en-UG' when 'ZA' then 'en-ZA' when 'EG' then 'en-EG' else 'en' end,
  default_timezone = case country_code when 'NG' then 'Africa/Lagos' when 'GH' then 'Africa/Accra' when 'KE' then 'Africa/Nairobi' when 'RW' then 'Africa/Kigali' when 'TZ' then 'Africa/Dar_es_Salaam' when 'UG' then 'Africa/Kampala' when 'ZA' then 'Africa/Johannesburg' when 'EG' then 'Africa/Cairo' else 'UTC' end,
  fiscal_year_start_month = coalesce(fiscal_year_start_month, 1),
  workweek_days = coalesce(workweek_days, array[1,2,3,4,5]),
  holiday_calendar_key = coalesce(holiday_calendar_key, lower(country_code) || '_public_holidays'),
  measurement_system = coalesce(measurement_system, 'metric');

update public.businesses b
set operating_country_code = 'NG', country_source = coalesce(country_source, 'global_default'),
    locale = coalesce(locale, 'en-NG'), timezone = coalesce(timezone, 'Africa/Lagos')
where operating_country_code is null and upper(coalesce(b.base_currency,'')) = 'NGN';

create or replace function public.set_business_country(
  p_business_id uuid,
  p_country_code text,
  p_source text default 'user_selected'
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_country text := upper(trim(p_country_code));
  v_source text := lower(coalesce(p_source, 'user_selected'));
  v_user uuid := auth.uid();
  v_row public.avenize_country_localizations%rowtype;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if v_source not in ('user_selected','business_profile','billing','global_default') then raise exception 'Invalid country source'; end if;
  if not exists (select 1 from public.businesses b where b.id=p_business_id and exists (select 1 from public.staff s where s.business_id=b.id and s.user_id=v_user and coalesce(s.is_active,s.active,true))) then raise exception 'Business access denied'; end if;
  select * into v_row from public.avenize_country_localizations where upper(country_code)=v_country and is_active=true limit 1;
  if not found then raise exception 'Country is not currently supported by Avenize: %', v_country; end if;
  update public.businesses set operating_country_code=v_country,country_source=v_source,country_confirmed_at=case when v_source='user_selected' then now() else country_confirmed_at end,base_currency=coalesce(v_row.currency_code,base_currency),locale=coalesce(v_row.default_locale,locale),timezone=coalesce(v_row.default_timezone,timezone),updated_at=now() where id=p_business_id;
  return jsonb_build_object('business_id',p_business_id,'country_code',v_row.country_code,'country_name',v_row.country_name,'currency_code',v_row.currency_code,'locale',v_row.default_locale,'timezone',v_row.default_timezone,'pricing_region',v_row.pricing_region,'policy_region',v_row.policy_region,'feature_region',v_row.feature_region,'source',v_source,'confirmed',v_source='user_selected');
end;
$$;

grant execute on function public.set_business_country(uuid,text,text) to authenticated;
revoke all on function public.set_business_country(uuid,text,text) from public;
