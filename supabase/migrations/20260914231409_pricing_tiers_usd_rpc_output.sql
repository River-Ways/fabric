create or replace function public.get_pricing_tiers()
returns jsonb
language sql
stable
security definer
set search_path to 'public', 'extensions', 'auth', 'storage', 'pg_temp'
as $$
  select jsonb_agg(
    jsonb_build_object(
      'plan_code', plan_code,
      'display_name', display_name,
      'tagline', tagline,
      'features', features,
      'monthly_cents', case
        when founding_period_ends_at is not null
          and now() > founding_period_ends_at
          and future_monthly_cents is not null
        then future_monthly_cents
        else founding_monthly_cents
      end,
      'yearly_cents', case
        when founding_period_ends_at is not null
          and now() > founding_period_ends_at
          and future_yearly_cents is not null
        then future_yearly_cents
        else founding_yearly_cents
      end,
      'usd_monthly_cents', usd_monthly_cents,
      'usd_yearly_cents', usd_yearly_cents,
      'is_founding_price', not (
        founding_period_ends_at is not null
        and now() > founding_period_ends_at
        and future_monthly_cents is not null
      ),
      'founding_label', founding_label,
      'founding_period_ends_at', founding_period_ends_at,
      'seats_included', seats_included,
      'is_popular', is_popular,
      'display_order', display_order
    )
    order by display_order
  )
  from public.pricing_tiers
  where is_sellable = true;
$$;

revoke all on function public.get_pricing_tiers() from public;
grant execute on function public.get_pricing_tiers() to anon, authenticated;
