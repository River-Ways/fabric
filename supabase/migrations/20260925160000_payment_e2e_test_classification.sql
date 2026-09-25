-- ============================================================================
-- Payment closeout: classify automated E2E/test activity in the ledger.
--
-- The production gates (`scripts/e2e-production.sh`,
-- `scripts/governance/production_certification.py`) provision disposable
-- `e2e-<stamp>@example.com` identities and drive REAL Paystack checkouts, so
-- their transactions are real provider activity. They are NOT customer
-- revenue and must never be reported as production payment health, revenue,
-- abandonment or customer recovery demand.
--
-- `example.com` is an IANA-reserved, non-routable domain: a genuine customer
-- cannot own such an address. An `e2e-...@example.com` initiator on the ledger
-- row is therefore durable EVIDENCE of test activity, not a behavioural
-- inference. Classification requires a positive signal (reserved identity,
-- explicit test flag, or the `production_e2e` provisioning marker); absence of
-- evidence leaves a row classified as production.
--
-- The transaction records are RETAINED and tagged — financial evidence is
-- never deleted to make a dashboard green.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Evidence-based classifier (pure; mirrors isTestPayment in paymentsCore.ts)
-- ----------------------------------------------------------------------------
create or replace function public.payment_is_e2e_test(p_metadata jsonb)
returns boolean
language sql
immutable
as $$
  select
    coalesce(p_metadata->>'test', '') in ('true', 't')
    or coalesce(p_metadata->>'is_test', '') in ('true', 't')
    or coalesce(p_metadata->>'source', '') = 'production_e2e'
    or lower(coalesce(p_metadata->>'payer_email', p_metadata->>'customer_email', ''))
         ~ '@([a-z0-9-]+\.)*example\.(com|org|net)$'
$$;

comment on function public.payment_is_e2e_test(jsonb) is
  'Evidence-based classifier for automated test/E2E payment rows: explicit test flag, production_e2e source, or a reserved example.com payer identity. Never infers test status from behaviour.';

-- ----------------------------------------------------------------------------
-- 2. Backfill: TAG confirmed test rows in place (no deletion, no status change)
-- ----------------------------------------------------------------------------
update public.payment_transactions t
set metadata = coalesce(t.metadata, '{}'::jsonb)
  || jsonb_build_object(
       'test', true,
       'test_reason', 'e2e/example.com identity or explicit test marker',
       'test_classified_at', now()
     )
where public.payment_is_e2e_test(t.metadata)
  and coalesce(t.metadata->>'test', '') <> 'true';

-- ----------------------------------------------------------------------------
-- 3. Payment funnel summary — production-only, with test activity split out
-- ----------------------------------------------------------------------------
create or replace function public.payment_funnel_summary(
  p_business_id uuid,
  p_days integer default 30
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_days integer := greatest(coalesce(p_days, 30), 1);
  v_result jsonb;
begin
  if not exists (
    select 1
    from public.staff s
    where s.user_id = auth.uid()
      and s.business_id = p_business_id
      and s.active = true
  ) then
    return jsonb_build_object('authorized', false);
  end if;

  with tx as (
    select
      t.amount_cents,
      t.status,
      public.payment_is_e2e_test(t.metadata) as is_test,
      lower(coalesce(t.metadata #>> '{paystack_status}', '')) as provider_status,
      lower(coalesce(t.metadata #>> '{gateway_response}', '')) as gateway_response
    from public.payment_transactions t
    where t.business_id = p_business_id
      and t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  classified as (
    select *,
      case
        when status = 'success' then 'successful'
        when provider_status = 'abandoned' then 'abandoned'
        when gateway_response like '%fraud%' then 'fraud_rejected'
        when provider_status in ('failed', 'reversed', 'cancelled') then 'failed'
        when status = 'processing' then 'processing'
        else 'pending'
      end as funnel_status
    from tx
  ),
  production as (select * from classified where not is_test),
  tests as (select * from classified where is_test)
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    -- Production (genuine customer) checkout funnels only.
    'total_checkouts', (select count(*) from production),
    'successful', (select count(*) from production where funnel_status = 'successful'),
    'abandoned', (select count(*) from production where funnel_status = 'abandoned'),
    'fraud_rejected', (select count(*) from production where funnel_status = 'fraud_rejected'),
    'failed', (select count(*) from production where funnel_status = 'failed'),
    'processing', (select count(*) from production where funnel_status = 'processing'),
    'pending', (select count(*) from production where funnel_status = 'pending'),
    'attempted_value', (select coalesce(sum(amount_cents), 0) from production) / 100.0,
    'abandoned_value', (select coalesce(sum(amount_cents) filter (where funnel_status = 'abandoned'), 0) from production) / 100.0,
    'successful_value', (select coalesce(sum(amount_cents) filter (where funnel_status = 'successful'), 0) from production) / 100.0,
    'fraud_rejected_value', (select coalesce(sum(amount_cents) filter (where funnel_status = 'fraud_rejected'), 0) from production) / 100.0,
    -- Automated test/E2E activity, reported separately and never as customer demand.
    'test_checkouts', (select count(*) from tests),
    'test_successful', (select count(*) from tests where funnel_status = 'successful'),
    'test_failed', (select count(*) from tests where funnel_status in ('failed','abandoned','fraud_rejected')),
    'test_value', (select coalesce(sum(amount_cents), 0) from tests) / 100.0,
    'test_successful_value', (select coalesce(sum(amount_cents) filter (where funnel_status = 'successful'), 0) from tests) / 100.0
  )
  into v_result;

  return v_result;
end;
$$;

revoke execute on function public.payment_funnel_summary(uuid, integer) from public, anon;
grant execute on function public.payment_funnel_summary(uuid, integer) to authenticated;

comment on function public.payment_funnel_summary(uuid, integer) is
  'Membership-gated Paystack checkout funnel summary over PRODUCTION customer transactions. Automated E2E/test activity (payment_is_e2e_test) is excluded from every production metric and reported in test_* keys. Preserves the canonical payment ledger states.';

-- ----------------------------------------------------------------------------
-- 4. Attribution revenue — exclude test activity from customer revenue
-- ----------------------------------------------------------------------------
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
      coalesce(nullif(t.metadata #>> '{attribution,campaign}', ''), '(no campaign)') as campaign,
      coalesce(nullif(t.metadata #>> '{attribution,source}', ''), 'direct') as source,
      coalesce(nullif(t.metadata #>> '{attribution,medium}', ''), 'none') as medium,
      t.status,
      t.amount_cents
    from public.payment_transactions t
    where t.business_id = p_business_id
      and t.provider = 'paystack'
      and not public.payment_is_e2e_test(t.metadata)
  ),
  rollup as (
    select
      campaign, source, medium,
      count(*) as checkouts,
      count(*) filter (where status = 'success') as successful,
      coalesce(sum(amount_cents) filter (where status = 'success'), 0) / 100.0 as revenue
    from tx
    group by campaign, source, medium
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'campaign', r.campaign,
    'source', r.source,
    'medium', r.medium,
    'checkouts', r.checkouts,
    'successful', r.successful,
    'revenue', r.revenue
  ) order by r.revenue desc, r.checkouts desc), '[]'::jsonb)
  into v_by_campaign
  from rollup r;

  select jsonb_build_object(
    'checkouts', count(*) filter (where not public.payment_is_e2e_test(t.metadata)),
    'successful', count(*) filter (where t.status = 'success' and not public.payment_is_e2e_test(t.metadata)),
    'revenue', coalesce(sum(t.amount_cents) filter (where t.status = 'success' and not public.payment_is_e2e_test(t.metadata)), 0) / 100.0,
    'attributed_checkouts', count(*) filter (where t.metadata #>> '{attribution,campaign}' is not null and not public.payment_is_e2e_test(t.metadata)),
    'test_checkouts', count(*) filter (where public.payment_is_e2e_test(t.metadata)),
    'test_revenue', coalesce(sum(t.amount_cents) filter (where t.status = 'success' and public.payment_is_e2e_test(t.metadata)), 0) / 100.0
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
        then 'No production checkouts recorded yet. Revenue attribution starts the moment a plan checkout is created.'
      when coalesce((v_totals ->> 'attributed_checkouts')::int, 0) = 0
        then 'Production checkouts exist but none carry campaign attribution yet. Campaign-tagged visits (UTM links) will appear here once they convert.'
      else null end
  );
end;
$$;

revoke execute on function public.attribution_revenue(uuid) from public, anon;
grant execute on function public.attribution_revenue(uuid) to authenticated;

comment on function public.attribution_revenue(uuid) is
  'Attribution -> revenue: per-campaign checkout/success/revenue rollup from the payment_transactions ledger over PRODUCTION customers. E2E/test activity is excluded from revenue and reported in test_revenue. Membership-guarded; honest empty buckets.';

-- ----------------------------------------------------------------------------
-- 5. Platform closeout report — the required separated totals
--    Production / E2E-test / failed-abandoned / reconciled / unresolved.
-- ----------------------------------------------------------------------------
create or replace function public.payment_closeout_report(p_days integer default 90)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_days integer := greatest(coalesce(p_days, 90), 1);
  v_result jsonb;
begin
  if not public.is_riverways_admin() then
    return jsonb_build_object('authorized', false);
  end if;

  with base as (
    select
      t.id,
      t.business_id,
      b.name as business_name,
      t.status,
      t.amount_cents,
      t.currency,
      t.provider_reference,
      public.payment_is_e2e_test(t.metadata) as is_test,
      lower(coalesce(t.metadata #>> '{paystack_status}', '')) as provider_status,
      lower(coalesce(t.metadata #>> '{gateway_response}', '')) as gateway_response,
      -- Requested-amount / fee evidence recorded by the provider verification
      -- path (paystack-webhook / paystack-verify / paystack-reconcile).
      nullif(t.metadata #>> '{provider_requested_amount}', '') is not null
        or nullif(t.metadata #>> '{provider_amount}', '') is not null as has_provider_evidence,
      nullif(t.metadata #>> '{fees}', '') is not null as has_fees,
      -- The checkout records the requested amount breakdown it computed.
      nullif(t.metadata #>> '{total_amount_cents}', '') is not null as has_requested_breakdown,
      coalesce((t.metadata #>> '{base_amount_cents}')::bigint, 0)
        + coalesce((t.metadata #>> '{tax_amount_cents}')::bigint, 0) as requested_from_breakdown,
      coalesce((t.metadata #>> '{total_amount_cents}')::bigint, -1) as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$;

revoke execute on function public.payment_closeout_report(integer) from public, anon;
grant execute on function public.payment_closeout_report(integer) to authenticated;

comment on function public.payment_closeout_report(integer) is
  'Riverways-admin payment closeout: separates production customer transactions, E2E/test activity, failed/abandoned, successfully reconciled, and genuinely unresolved transactions. E2E rows are tagged, never deleted.';
