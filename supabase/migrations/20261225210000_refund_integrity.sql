-- Historical migration restored from the production migration ledger:
-- version 20261225210000, name refund_integrity.
-- The production database already records this version as applied.

alter table public.payment_transactions
  drop constraint if exists payment_transactions_status_check;
alter table public.payment_transactions
  add constraint payment_transactions_status_check
  check (status = any (array['pending'::text, 'processing'::text, 'success'::text, 'failed'::text, 'refunded'::text]));

create table public.payment_refund_events (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  provider text not null,
  provider_reference text not null,
  refund_id text not null,
  event_type text not null,
  amount_cents bigint not null,
  currency text not null default 'NGN',
  scope text not null,
  ledger_status_before text,
  applied_at timestamptz not null default now(),
  metadata jsonb not null default '{}'::jsonb,
  constraint payment_refund_events_amount_check check (amount_cents > 0),
  constraint payment_refund_events_provider_check check (provider = any (array['paystack'::text, 'paddle'::text])),
  constraint payment_refund_events_scope_check check (scope = any (array['full'::text, 'partial'::text, 'reversal'::text, 'pre_settlement'::text])),
  constraint payment_refund_events_identity_key unique (provider, refund_id)
);

create index idx_payment_refund_events_reference
  on public.payment_refund_events (provider, provider_reference, applied_at desc);

alter table public.payment_refund_events enable row level security;
revoke all on table public.payment_refund_events from public, anon, authenticated;
grant all on table public.payment_refund_events to service_role;

CREATE OR REPLACE FUNCTION public.enforce_payment_transaction_transition()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$ begin if new.status is distinct from old.status then if not ((old.status='pending' and new.status in ('processing','success','failed')) or (old.status='processing' and new.status in ('success','failed')) or (old.status='success' and new.status='refunded') or old.status=new.status) then raise exception 'Illegal payment transaction transition: % -> %',old.status,new.status using errcode='23514'; end if; end if; new.updated_at:=now(); return new; end; $function$;begin
  if new.status is distinct from old.status then
    if not (
      (old.status = 'pending' and new.status in ('processing', 'success', 'failed'))
      or (old.status = 'processing' and new.status in ('success', 'failed'))
      or (old.status = 'success' and new.status = 'refunded')
      or old.status = new.status
    ) then
      raise exception 'Illegal payment transaction transition: % -> %', old.status, new.status
        using errcode = '23514';
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.apply_payment_refund(p_provider text, p_reference text, p_refund_id text, p_amount_cents bigint, p_event_type text, p_metadata jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_ledger        public.payment_transactions;
  v_refunded      bigint;
  v_scope         text;
  v_kind          text;
  v_inserted      uuid;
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
    return jsonb_build_object('applied', false, 'already_applied', true,
                              'business_id', v_ledger.business_id);
  end if;

  -- A refund before settlement is recorded, nothing more. The transition guard
  -- forbids pending -> refunded and there is no entitlement to revoke yet.
  if v_ledger.status <> 'success' then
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
     and ledger_status_before = 'success';

  if v_kind = 'reversal' then
    v_scope := 'reversal';
  elsif v_refunded >= v_ledger.amount_cents then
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
$function$;declare
  v_ledger public.payment_transactions;
  v_refunded bigint;
  v_scope text;
  v_kind text;
  v_inserted uuid;
  v_entitlement text;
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
    return jsonb_build_object('applied', false, 'already_applied', true,
                              'business_id', v_ledger.business_id);
  end if;

  if v_ledger.status <> 'success' then
    return jsonb_build_object(
      'applied', false,
      'reason', 'not_settled',
      'status', v_ledger.status,
      'business_id', v_ledger.business_id
    );
  end if;

  select coalesce(sum(amount_cents), 0) into v_refunded
    from public.payment_refund_events
   where provider = lower(p_provider)
     and provider_reference = p_reference
     and ledger_status_before = 'success';

  if v_kind = 'reversal' then
    v_scope := 'reversal';
  elsif v_refunded >= v_ledger.amount_cents then
    v_scope := 'full';
  else
    v_scope := 'partial';
  end if;

  update public.payment_refund_events
     set scope = v_scope
   where id = v_inserted;

  if v_scope = 'partial' then
    return jsonb_build_object(
      'applied', true,
      'refund_scope', 'partial',
      'refunded_cents', v_refunded,
      'business_id', v_ledger.business_id
    );
  end if;

  update public.payment_transactions
     set status = 'refunded',
         metadata = coalesce(v_ledger.metadata, '{}'::jsonb)
                    || jsonb_build_object('refund_scope', v_scope,
                                          'refund_id', p_refund_id,
                                          'refund_event', v_kind),
         updated_at = now()
   where id = v_ledger.id;

  update public.business_subscriptions
     set status = 'cancelled',
         cancelled_at = now(),
         updated_at = now()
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
$function$;

revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from public, anon, authenticated;
grant execute on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) to service_role;
