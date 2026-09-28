-- Growth unit economics: governed, evidence-only acquisition metrics.
-- CAC uses recorded marketing expense cashflow entries / new customers.
-- Activation uses unique workspace_activated users / unique sign_up users.
-- LTV is deliberately labelled a realized-revenue-per-customer proxy: a true
-- forward lifetime value needs retention/churn assumptions and is not invented.

create or replace function public.growth_unit_economics(
  p_business_id uuid,
  p_days integer default 90
)
returns jsonb
language plpgsql
security invoker
as $$
declare
  v_days integer := greatest(1, least(coalesce(p_days, 90), 3650));
  v_from timestamptz := now() - make_interval(days => v_days);
  v_signups integer := 0;
  v_activated integer := 0;
  v_marketing_spend numeric := 0;
  v_new_customers integer := 0;
  v_realized_revenue numeric := 0;
  v_customers integer := 0;
begin
  if not (select private.can_access_business(p_business_id)) then
    raise exception 'Not authorized';
  end if;

  select count(distinct user_id) filter (where event_name = 'sign_up' and user_id is not null),
         count(distinct user_id) filter (where event_name = 'workspace_activated' and user_id is not null)
    into v_signups, v_activated
  from public.analytics_events
  where business_id = p_business_id
    and created_at >= v_from;

  select coalesce(sum(amount),0)
    into v_marketing_spend
  from public.cashflow_entries
  where business_id = p_business_id
    and type = 'expense'
    and lower(coalesce(category,'')) like '%marketing%'
    and created_at >= v_from;

  with first_paid as (
    select lower(trim(client_name)) as customer_key,
           min(created_at) as first_paid_at
    from public.invoices
    where business_id = p_business_id
      and lower(status) = 'paid'
      and nullif(trim(client_name),'') is not null
    group by lower(trim(client_name))
  )
  select count(*) filter (where first_paid_at >= v_from)
    into v_new_customers
  from first_paid;

  select count(distinct lower(trim(client_name))), coalesce(sum(total),0)
    into v_customers, v_realized_revenue
  from public.invoices
  where business_id = p_business_id
    and lower(status) = 'paid'
    and nullif(trim(client_name),'') is not null;

  return jsonb_build_object(
    'business_id', p_business_id,
    'period_days', v_days,
    'activation', jsonb_build_object(
      'signups', v_signups,
      'activated_users', v_activated,
      'rate', case when v_signups > 0 then round(v_activated::numeric / v_signups, 4) else null end,
      'status', case when v_signups > 0 then 'measurable' else 'insufficient_data' end
    ),
    'cac', jsonb_build_object(
      'marketing_spend', v_marketing_spend,
      'new_customers', v_new_customers,
      'value', case when v_new_customers > 0 then round(v_marketing_spend / v_new_customers, 2) else null end,
      'status', case
        when v_new_customers = 0 then 'insufficient_data'
        when v_marketing_spend = 0 then 'no_recorded_marketing_spend'
        else 'measurable'
      end,
      'formula', 'recorded marketing expense / customers with first paid invoice in period'
    ),
    'ltv_proxy', jsonb_build_object(
      'realized_revenue', v_realized_revenue,
      'customers', v_customers,
      'value', case when v_customers > 0 then round(v_realized_revenue / v_customers, 2) else null end,
      'status', case when v_customers > 0 then 'measurable_proxy' else 'insufficient_data' end,
      'formula', 'all-time collected invoice revenue / distinct paid invoice customer names',
      'note', 'This is realized revenue per customer, not a forecast of future lifetime value.'
    ),
    'evidence', jsonb_build_array('analytics_events','cashflow_entries','invoices')
  );
end;
$$;

revoke execute on function public.growth_unit_economics(uuid,integer) from public, anon;
grant execute on function public.growth_unit_economics(uuid,integer) to authenticated;

comment on function public.growth_unit_economics(uuid,integer) is
  'Governed growth metrics: activation, recorded-spend CAC, and realized revenue/customer LTV proxy. Honest nulls when source data is insufficient.';
