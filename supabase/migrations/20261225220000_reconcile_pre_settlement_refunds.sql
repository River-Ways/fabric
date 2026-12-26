-- Ads Gate F-03 follow-up: reconcile a refund delivered before payment settlement.
-- The original refund row is retained and re-applied exactly once when the ledger
-- transitions to success. This closes the provider-event ordering gap.
create or replace function public.apply_payment_refund(
  p_provider        text,
  p_reference       text,
  p_refund_id       text,
  p_amount_cents    bigint,
  p_event_type      text,
  p_metadata        jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_ledger        public.payment_transactions;
  v_refunded      bigint;
  v_scope         text;
  v_kind          text;
  v_inserted      uuid;
  v_existing      public.payment_refund_events;
  v_entitlement   text;
begin
  if coalesce(btrim(p_reference), '') = '' or coalesce(btrim(p_refund_id), '') = '' then
    raise exception 'reference and refund id are required' using errcode = '22023';
  end if;
  if p_amount_cents is null or p_amount_cents <= 0 then
    raise exception 'amount_cents must be positive' using errcode = '22023';
  end if;

  v_kind := case
              when p_event_type like 'charge.dispute%' then 'reversal'
              else 'refund'
            end;

  -- Lock the payment so a refund and a settlement cannot interleave.
  select * into v_ledger
    from public.payment_transactions
   where provider = lower(p_provider)
     and provider_reference = p_reference
     for update;

  if not found then
    return jsonb_build_object('applied', false, 'reason', 'unknown_reference');
  end if;

  -- Idempotency: the refund id is the key. A duplicate delivery inserts nothing.
  insert into public.payment_refund_events (
    business_id, provider, provider_reference, refund_id, event_type,
    amount_cents, currency, scope, ledger_status_before, metadata
  )
  values (
    v_ledger.business_id, lower(p_provider), p_reference, p_refund_id, v_kind,
    p_amount_cents, v_ledger.currency, 'pre_settlement', v_ledger.status,
    coalesce(p_metadata, '{}'::jsonb)
  )
  on conflict (provider, refund_id) do nothing
  returning id into v_inserted;

  if v_inserted is null then
    -- A duplicate delivery normally stops here. The one exception is a refund
    -- recorded while its payment was pending: when settlement later succeeds,
    -- the payment-status trigger re-enters this function to reconcile that
    -- same provider refund id. Promote the existing row and apply it exactly once.
    select * into v_existing
      from public.payment_refund_events
     where provider = lower(p_provider)
       and refund_id = p_refund_id
     for update;

    if not found or v_existing.scope <> 'pre_settlement'
       or v_ledger.status not in ('success', 'refunded') then
      return jsonb_build_object('applied', false, 'already_applied', true,
                                'business_id', v_ledger.business_id);
    end if;

    v_inserted := v_existing.id;
    update public.payment_refund_events
       set ledger_status_before = v_ledger.status
     where id = v_inserted;
  end if;

  -- A refund before settlement is recorded only. Once the payment is settled,
  -- the settlement trigger re-enters this function and applies the same event.
  if v_ledger.status not in ('success', 'refunded') then
    return jsonb_build_object(
      'applied', false,
      'reason', 'not_settled',
      'status', v_ledger.status,
      'business_id', v_ledger.business_id
    );
  end if;

  -- Full or partial? Cumulative across every refund applied to this payment.
  select coalesce(sum(amount_cents), 0) into v_refunded
    from public.payment_refund_events
   where provider = lower(p_provider)
     and provider_reference = p_reference
     and ledger_status_before in ('success', 'refunded');

  if v_kind = 'reversal' then
    v_scope := 'reversal';
  elsif v_refunded >= v_ledger.amount_cents or v_ledger.status = 'refunded' then
    v_scope := 'full';
  else
    v_scope := 'partial';
  end if;

  update public.payment_refund_events
     set scope = v_scope
   where id = v_inserted;

  -- Partial refunds leave access alone: the customer kept the purchase.
  if v_scope = 'partial' then
    return jsonb_build_object(
      'applied', true,
      'refund_scope', 'partial',
      'refunded_cents', v_refunded,
      'business_id', v_ledger.business_id
    );
  end if;

  -- Full refund or reversal: the money is going back, so the access it bought
  -- ends now. The payment row keeps paid_at / verified_at / amount_cents — only
  -- its status moves, which is the truthful description of what happened.
  update public.payment_transactions
     set status     = 'refunded',
         metadata   = coalesce(v_ledger.metadata, '{}'::jsonb)
                      || jsonb_build_object('refund_scope', v_scope,
                                            'refund_id', p_refund_id,
                                            'refund_event', v_kind),
         updated_at = now()
   where id = v_ledger.id;

  -- The AFTER trigger sync_entitlement_from_subscription downgrades the
  -- entitlement to free inside this same transaction.
  update public.business_subscriptions
     set status       = 'cancelled',
         cancelled_at = now(),
         updated_at   = now()
   where business_id = v_ledger.business_id
     and status = 'active';

  select e.plan into v_entitlement
    from public.business_entitlements e
   where e.business_id = v_ledger.business_id;

  return jsonb_build_object(
    'applied', true,
    'refund_scope', v_scope,
    'refunded_cents', v_refunded,
    'business_id', v_ledger.business_id,
    'ledger_status', 'refunded',
    'entitlement_plan', v_entitlement
  );
end;
$fn$;
;

create or replace function public.reconcile_pre_settlement_refunds()
returns trigger
language plpgsql
security definer
set search_path = ''
as $trigger$
declare
  v_refund record;
begin
  if new.status = 'success' and old.status is distinct from new.status then
    for v_refund in
      select refund_id, amount_cents, event_type, metadata
        from public.payment_refund_events
       where provider = new.provider
         and provider_reference = new.provider_reference
         and scope = 'pre_settlement'
       order by applied_at, id
    loop
      perform public.apply_payment_refund(
        new.provider,
        new.provider_reference,
        v_refund.refund_id,
        v_refund.amount_cents,
        v_refund.event_type,
        v_refund.metadata
      );
    end loop;
  end if;
  return new;
end;
$trigger$;

comment on function public.reconcile_pre_settlement_refunds() is
  'Re-applies recorded pre-settlement Paystack/Paddle refunds atomically when a payment transitions to success.';

drop trigger if exists trg_reconcile_pre_settlement_refunds on public.payment_transactions;
create trigger trg_reconcile_pre_settlement_refunds
after update of status on public.payment_transactions
for each row
when (old.status is distinct from new.status and new.status = 'success')
execute function public.reconcile_pre_settlement_refunds();

revoke all on function public.reconcile_pre_settlement_refunds() from public, anon, authenticated;
revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from public, anon, authenticated;
grant execute on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) to service_role;

comment on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) is
  'Ads Gate F-03: apply provider refunds/reversals idempotently. Full refunds and reversals revoke access; partial refunds retain access. A refund received before settlement is recorded and automatically reconciled by the payment status trigger when settlement later succeeds.';
