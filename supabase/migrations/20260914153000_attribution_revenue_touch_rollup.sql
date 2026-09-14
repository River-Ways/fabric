-- Extend the existing revenue attribution view so campaign analysis can
-- distinguish original acquisition from the last campaign touch.

create or replace function public.attribution_revenue(p_business_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_by_campaign jsonb;
  v_totals jsonb;
begin
  if not exists (
    select 1 from public.get_current_staff() cs where cs.business_id = p_business_id
  ) then
    return jsonb_build_object('authorized', false);
  end if;

  with tx as (
    select
      coalesce(nullif(t.metadata #>> '{attribution,campaign}', ''), '(no campaign)') as last_campaign,
      coalesce(nullif(t.metadata #>> '{attribution,source}', ''), 'direct') as last_source,
      coalesce(nullif(t.metadata #>> '{attribution,medium}', ''), 'none') as last_medium,
      coalesce(nullif(t.metadata #>> '{attribution,firstCampaign}', ''), '(no first campaign)') as first_campaign,
      coalesce(nullif(t.metadata #>> '{attribution,firstSource}', ''), 'direct') as first_source,
      coalesce(nullif(t.metadata #>> '{attribution,firstMedium}', ''), 'none') as first_medium,
      t.status,
      t.amount_cents
    from public.payment_transactions t
    where t.business_id = p_business_id and t.provider = 'paystack'
  ),
  rollup as (
    select
      first_campaign,
      first_source,
      first_medium,
      last_campaign,
      last_source,
      last_medium,
      count(*) as checkouts,
      count(*) filter (where status = 'success') as successful,
      coalesce(sum(amount_cents) filter (where status = 'success'), 0) / 100.0 as revenue
    from tx
    group by first_campaign, first_source, first_medium, last_campaign, last_source, last_medium
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'first_touch', jsonb_build_object(
      'campaign', r.first_campaign,
      'source', r.first_source,
      'medium', r.first_medium
    ),
    'last_touch', jsonb_build_object(
      'campaign', r.last_campaign,
      'source', r.last_source,
      'medium', r.last_medium
    ),
    'checkouts', r.checkouts,
    'successful', r.successful,
    'revenue', r.revenue
  ) order by r.revenue desc, r.checkouts desc), '[]'::jsonb)
  into v_by_campaign
  from rollup r;

  select jsonb_build_object(
    'checkouts', count(*),
    'successful', count(*) filter (where t.status = 'success'),
    'revenue', coalesce(sum(t.amount_cents) filter (where t.status = 'success'), 0) / 100.0,
    'attributed_checkouts', count(*) filter (where t.metadata #>> '{attribution,campaign}' is not null),
    'first_touch_attributed_checkouts', count(*) filter (where t.metadata #>> '{attribution,firstSource}' is not null)
  )
  into v_totals
  from public.payment_transactions t
  where t.business_id = p_business_id and t.provider = 'paystack';

  return jsonb_build_object(
    'authorized', true,
    'totals', coalesce(v_totals, '{}'::jsonb),
    'by_campaign', v_by_campaign,
    'note', case
      when coalesce((v_totals ->> 'checkouts')::int, 0) = 0
        then 'No checkouts recorded yet. Revenue attribution starts the moment a plan checkout is created.'
      when coalesce((v_totals ->> 'attributed_checkouts')::int, 0) = 0
        then 'Checkouts exist but none carry campaign attribution yet. Campaign-tagged visits (UTM links) will appear here once they convert.'
      else null end
  );
end;
$$;

revoke execute on function public.attribution_revenue(uuid) from public, anon;
grant execute on function public.attribution_revenue(uuid) to authenticated;
