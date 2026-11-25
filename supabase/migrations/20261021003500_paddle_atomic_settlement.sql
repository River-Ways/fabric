-- USD paid-acquisition remediation. Deliberately additive, staged behind a
-- verified restorable DB backup and fresh-PG staging tests. NEVER auto-apply.
--
-- The live business_subscriptions_provider_check omitted Paddle even though
-- the Paddle webhook uses provider='paddle'. The old handler also wrote
-- payment_transactions.status='success' before entitlement/accounting, and
-- inserted payments.type='receive', which the live table rejects.
alter table public.business_subscriptions
  drop constraint if exists business_subscriptions_provider_check;
alter table public.business_subscriptions
  add constraint business_subscriptions_provider_check
  check (provider in ('paystack','flutterwave','stripe','manual','paddle'));

create unique index if not exists subscription_payments_paddle_reference_unique
  on public.subscription_payments (provider, provider_payment_id)
  where provider = 'paddle' and provider_payment_id is not null;

create unique index if not exists payments_paddle_reference_unique
  on public.payments (business_id, provider, provider_reference)
  where provider = 'paddle' and provider_reference is not null;

-- Authorized exclusively to the service role, and only callable after
-- independent Paddle webhook HMAC verification. The row lock serializes
-- duplicate events, the whole function is one transaction, and success is LAST.
create or replace function public.settle_verified_paddle_subscription(
  p_transaction_id text,
  p_price_id text,
  p_subtotal_cents bigint,
  p_discount_cents bigint,
  p_tax_cents bigint,
  p_total_cents bigint,
  p_paid_at timestamptz,
  p_subscription_id text default null,
  p_customer_id text default null,
  p_next_billing_at timestamptz default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_tx public.payment_transactions%rowtype;
  v_subscription_id uuid;
  v_price_cents bigint;
  v_paid_at timestamptz;
  v_next_at timestamptz;
  v_name text;
begin
  if p_transaction_id is null or length(btrim(p_transaction_id)) = 0
     or length(p_transaction_id) > 200
     or p_price_id is null or length(btrim(p_price_id)) = 0
     or length(p_price_id) > 200
     or p_subtotal_cents is null or p_subtotal_cents <= 0
     or p_subtotal_cents > 2147483647
     or p_discount_cents is distinct from 0
     or p_tax_cents is null or p_tax_cents < 0
     or p_total_cents is null or p_total_cents <= 0
     or p_total_cents > 2147483647
     or not (p_total_cents = p_subtotal_cents + p_tax_cents or p_total_cents = p_subtotal_cents)
     or length(coalesce(p_customer_id, '')) > 200
     or length(coalesce(p_subscription_id, '')) > 200
  then
    raise exception 'Invalid verified Paddle transaction amounts or identifiers'
      using errcode = '22023';
  end if;

  select * into v_tx from public.payment_transactions
    where provider = 'paddle' and provider_reference = p_transaction_id
    for update;
  if not found then
    raise exception 'Unknown Paddle transaction' using errcode = '23514';
  end if;

  if v_tx.kind <> 'subscription_checkout' or v_tx.currency <> 'USD'
     or v_tx.plan_code not in ('starter','team','business','pro','scale')
     or v_tx.billing_cycle not in ('monthly','yearly')
     or coalesce(v_tx.metadata->>'paddle_price_id','') <> p_price_id
  then
    raise exception 'Paddle provider evidence disagrees with checkout ledger'
      using errcode = '23514';
  end if;

  v_price_cents := nullif(v_tx.metadata->>'expected_price_cents','')::bigint;
  if v_price_cents is null or v_price_cents <> p_subtotal_cents then
    raise exception 'Paddle net price differs from server-controlled catalog'
      using errcode = '23514';
  end if;
  if v_tx.amount_cents is not null and v_tx.amount_cents <> p_total_cents then
    raise exception 'Paddle gross charge differs from previously verified ledger'
      using errcode = '23514';
  end if;

  if v_tx.status = 'success' then
    if not exists (
      select 1 from public.payments p
      where p.business_id = v_tx.business_id
        and p.provider = 'paddle' and p.provider_reference = p_transaction_id
        and p.amount = p_total_cents::numeric / 100
        and p.currency = 'USD' and p.status = 'completed'
    ) or not exists (
      select 1 from public.subscription_payments sp
      where sp.business_id = v_tx.business_id
        and sp.provider = 'paddle' and sp.provider_payment_id = p_transaction_id
        and sp.amount_cents = p_total_cents and sp.status = 'successful'
    ) or not exists (
      select 1 from public.business_subscriptions bs
      where bs.business_id = v_tx.business_id
    ) then
      raise exception 'Historical Paddle success lacks accounting or receipt; reconcile'
        using errcode = '23514';
    end if;
    return jsonb_build_object('status','already_settled','reference',p_transaction_id);
  end if;
  if v_tx.status not in ('pending','processing') then
    raise exception 'Paddle transaction is terminal; manual reconciliation required'
      using errcode = '23514';
  end if;

  v_paid_at := coalesce(p_paid_at, now());
  v_next_at := coalesce(p_next_billing_at,
    case when v_tx.billing_cycle = 'yearly' then v_paid_at + interval '1 year'
         else v_paid_at + interval '1 month' end);
  v_name := initcap(v_tx.plan_code);

  insert into public.business_subscriptions (
    business_id, provider, provider_customer_code, provider_subscription_code,
    plan_code, plan_name, status, billing_cycle, amount_cents, currency,
    start_date, next_billing_date, cancel_at_period_end, cancelled_at,
    last_payment_reference, updated_at
  ) values (
    v_tx.business_id, 'paddle', nullif(p_customer_id,''),
    nullif(p_subscription_id,''), v_tx.plan_code, v_name, 'active',
    v_tx.billing_cycle, v_price_cents::integer, 'USD',
    v_paid_at, v_next_at, false, null, p_transaction_id, now()
  )
  on conflict (business_id) do update set
    provider = excluded.provider,
    provider_customer_code = excluded.provider_customer_code,
    provider_subscription_code = excluded.provider_subscription_code,
    plan_code = excluded.plan_code, plan_name = excluded.plan_name,
    status = 'active', billing_cycle = excluded.billing_cycle,
    amount_cents = excluded.amount_cents, currency = excluded.currency,
    start_date = excluded.start_date,
    next_billing_date = excluded.next_billing_date,
    cancel_at_period_end = false, cancelled_at = null,
    last_payment_reference = excluded.last_payment_reference,
    updated_at = now()
  where public.business_subscriptions.start_date <= excluded.start_date
  returning id into v_subscription_id;

  if v_subscription_id is null then
    select id into v_subscription_id from public.business_subscriptions
      where business_id = v_tx.business_id;
    if v_subscription_id is null then
      raise exception 'Paddle subscription resolution failed' using errcode = '23514';
    end if;
  end if;

  insert into public.subscription_payments (
    business_id,subscription_id,provider,provider_payment_id,amount_cents,
    currency,status,description,paid_at
  ) values (
    v_tx.business_id,v_subscription_id,'paddle',p_transaction_id,
    p_total_cents::integer,'USD','successful',
    v_name || ' plan (' || v_tx.billing_cycle || ')',v_paid_at
  )
  on conflict (provider, provider_payment_id)
    where provider = 'paddle' and provider_payment_id is not null
  do nothing;

  if not exists (
    select 1 from public.subscription_payments sp
    where sp.business_id = v_tx.business_id and sp.provider='paddle'
      and sp.provider_payment_id = p_transaction_id
      and sp.amount_cents = p_total_cents
      and sp.currency='USD' and sp.status='successful'
  ) then
    raise exception 'Paddle receipt reference is inconsistent' using errcode='23514';
  end if;

  insert into public.payments (
    business_id,date,amount,type,method,description,reference,status,
    allocation_status,provider,currency,provider_reference,
    payment_type,payment_method,idempotency_key
  ) values (
    v_tx.business_id,v_paid_at::date,p_total_cents::numeric / 100,
    'income','paddle','Paddle subscription payment',p_transaction_id,
    'completed','unallocated','paddle','USD',p_transaction_id,
    'receive','paddle','paddle:' || p_transaction_id
  )
  on conflict (business_id, idempotency_key)
    where idempotency_key is not null
  do nothing;

  if not exists (
    select 1 from public.payments p
    where p.business_id = v_tx.business_id
      and p.idempotency_key = 'paddle:' || p_transaction_id
      and p.provider = 'paddle' and p.provider_reference = p_transaction_id
      and p.type = 'income' and p.payment_type = 'receive'
      and p.amount = p_total_cents::numeric / 100
      and p.currency = 'USD' and p.status = 'completed'
  ) then
    raise exception 'Paddle accounting reference is inconsistent' using errcode='23514';
  end if;

  update public.payment_transactions
    set status='success', amount_cents=p_total_cents::integer,
        verified_at=now(), paid_at=v_paid_at,
        metadata=coalesce(v_tx.metadata,'{}'::jsonb) ||
          jsonb_build_object('paddle_status','completed',
            'paddle_subtotal_cents',p_subtotal_cents,
            'paddle_tax_cents',p_tax_cents,
            'paddle_total_cents',p_total_cents,
            'paddle_subscription_id',p_subscription_id,
            'paddle_customer_id',p_customer_id),
        updated_at=now()
    where id=v_tx.id;

  return jsonb_build_object('status','settled','reference',p_transaction_id);
end
$function$;

revoke all on function public.settle_verified_paddle_subscription(
  text,text,bigint,bigint,bigint,bigint,timestamptz,text,text,timestamptz
) from public, anon, authenticated;
grant execute on function public.settle_verified_paddle_subscription(
  text,text,bigint,bigint,bigint,bigint,timestamptz,text,text,timestamptz
) to service_role;


-- Signed lifecycle events may arrive out of order. Serialize each update
-- and discard events older than the subscription's last verified provider event.
alter table public.business_subscriptions
  add column if not exists paddle_last_event_at timestamptz;

create or replace function public.apply_verified_paddle_lifecycle(
  p_business_id uuid,
  p_subscription_id text,
  p_status text,
  p_cancel_at_period_end boolean,
  p_cancelled_at timestamptz,
  p_next_billing_at timestamptz,
  p_occurred_at timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_id uuid;
begin
  if p_business_id is null or
     p_subscription_id is null or length(btrim(p_subscription_id)) = 0 or
     length(p_subscription_id) > 200 or
     p_status not in ('active','cancelled','past_due','paused') or
     p_occurred_at is null then
     raise exception 'Invalid Paddle lifecycle event arguments'
       using errcode = '22023';
  end if;
  update public.business_subscriptions bs
    set status = p_status,
        cancel_at_period_end = coalesce(p_cancel_at_period_end,false),
        cancelled_at = case when p_status = 'cancelled'
          then coalesce(p_cancelled_at,p_occurred_at) else null end,
        next_billing_date = coalesce(p_next_billing_at,bs.next_billing_date),
        paddle_last_event_at = p_occurred_at,
        updated_at = now()
    where bs.business_id = p_business_id
      and bs.provider = 'paddle'
      and bs.provider_subscription_code = p_subscription_id
      and bs.start_date <= p_occurred_at
      and (bs.paddle_last_event_at is null or bs.paddle_last_event_at < p_occurred_at)
    returning bs.id into v_id;
  return jsonb_build_object('status', case when v_id is null then 'ignored' else 'updated' end);
end
$function$;
revoke all on function public.apply_verified_paddle_lifecycle(
 uuid,text,text,boolean,timestamptz,timestamptz,timestamptz
) from public, anon, authenticated;
grant execute on function public.apply_verified_paddle_lifecycle(
 uuid,text,text,boolean,timestamptz,timestamptz,timestamptz
) to service_role;
