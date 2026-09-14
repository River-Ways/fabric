alter table public.pricing_tiers
  add column if not exists usd_monthly_cents bigint,
  add column if not exists usd_yearly_cents bigint;

update public.pricing_tiers
set usd_monthly_cents = case plan_code
    when 'starter' then 1900
    when 'team' then 5900
    when 'business' then 14900
    when 'pro' then 29900
    when 'scale' then 69900
    else usd_monthly_cents
  end,
  usd_yearly_cents = case plan_code
    when 'starter' then 19000
    when 'team' then 59000
    when 'business' then 149000
    when 'pro' then 299000
    when 'scale' then 699000
    else usd_yearly_cents
  end
where plan_code in ('starter', 'team', 'business', 'pro', 'scale');

create or replace function public.plan_price_usd_cents(p_plan_code text, p_billing_cycle text)
returns bigint
language sql
stable
security definer
set search_path = public, extensions, auth, storage, pg_temp
as $$
  select case lower(p_billing_cycle)
    when 'yearly' then usd_yearly_cents
    else usd_monthly_cents
  end
  from public.pricing_tiers
  where plan_code = p_plan_code
    and is_sellable = true;
$$;

revoke all on function public.plan_price_usd_cents(text, text) from public;
grant execute on function public.plan_price_usd_cents(text, text) to authenticated;
