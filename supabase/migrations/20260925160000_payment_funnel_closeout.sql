-- Payment funnel closeout: expose checkout outcome metrics without changing
-- the canonical payment ledger state machine.
--
-- Paystack can report "abandoned" or a fraud-related gateway response while
-- Avenize's ledger remains in the canonical failed state. The provider outcome
-- is preserved in payment_transactions.metadata.paystack_status /
-- gateway_response so operators can distinguish abandonment from rejection.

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
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'total_checkouts', count(*),
    'successful', count(*) filter (where funnel_status = 'successful'),
    'abandoned', count(*) filter (where funnel_status = 'abandoned'),
    'fraud_rejected', count(*) filter (where funnel_status = 'fraud_rejected'),
    'failed', count(*) filter (where funnel_status = 'failed'),
    'processing', count(*) filter (where funnel_status = 'processing'),
    'pending', count(*) filter (where funnel_status = 'pending'),
    'attempted_value', coalesce(sum(amount_cents), 0) / 100.0,
    'abandoned_value', coalesce(sum(amount_cents) filter (where funnel_status = 'abandoned'), 0) / 100.0,
    'successful_value', coalesce(sum(amount_cents) filter (where funnel_status = 'successful'), 0) / 100.0,
    'fraud_rejected_value', coalesce(sum(amount_cents) filter (where funnel_status = 'fraud_rejected'), 0) / 100.0
  )
  into v_result
  from classified;

  return v_result;
end;
$$;

revoke execute on function public.payment_funnel_summary(uuid, integer) from public, anon;
grant execute on function public.payment_funnel_summary(uuid, integer) to authenticated;

comment on function public.payment_funnel_summary(uuid, integer) is
  'Membership-gated Paystack checkout funnel summary. Distinguishes provider abandonment and fraud-related gateway responses from generic failures while preserving the canonical payment ledger states.';
