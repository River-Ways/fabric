-- Paystack settlement is one PostgreSQL transaction: ledger, subscription/entitlement,
-- receipt, invoice and accounting entry either ALL commit or ALL roll back.
-- The companion 20261021000500 migration enforces provider-reference uniqueness.
-- This function is ONLY callable by the service_role after server-side Paystack verification.
create or replace function public.settle_verified_paystack_payment(
  p_reference text,
  p_requested_amount_cents bigint,
  p_gross_amount_cents bigint,
  p_currency text,
  p_paid_at timestamptz,
  p_provider_metadata jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_tx public.payment_transactions%rowtype;
  v_invoice public.invoices%rowtype;
  v_subscription_id uuid;
  v_paid_at timestamptz;
  v_cycle text;
  v_plan text;
  v_plan_name text;
  v_base_amount integer;
  v_invoice_id uuid;
  v_new_paid numeric;
  v_balance numeric;
  v_provider_metadata jsonb;
begin
  if p_reference is null or length(btrim(p_reference)) = 0 or length(p_reference) > 200
     or p_requested_amount_cents is null or p_requested_amount_cents <= 0
     or p_gross_amount_cents is null or p_gross_amount_cents < p_requested_amount_cents
     or p_currency is null or length(p_currency) > 8
  then
    raise exception 'Invalid verified Paystack settlement arguments' using errcode = '22023';
  end if;

  -- Provider callbacks and browser returns serialize on one immutable reference.
  select * into v_tx from public.payment_transactions
   where provider = 'paystack' and provider_reference = p_reference
   for update;
  if not found then
    raise exception 'Unknown Paystack transaction reference' using errcode = '22023';
  end if;
  if v_tx.amount_cents is null or v_tx.amount_cents <= 0
     or p_requested_amount_cents <> v_tx.amount_cents
     or p_currency <> v_tx.currency
  then
    raise exception 'Verified amount or currency differs from payment ledger' using errcode = '23514';
  end if;

  if v_tx.kind not in ('subscription', 'subscription_checkout', 'invoice') then
    raise exception 'Unsupported Paystack payment kind' using errcode = '23514';
  end if;

  if v_tx.status = 'success' then
    -- Older non-atomic settlement paths could set the ledger to success before
    -- accounting, entitlement or receipt writes. Never falsely certify those.
    if not exists (
      select 1 from public.payments p
      where p.business_id = v_tx.business_id
        and p.provider = 'paystack'
        and p.provider_reference = p_reference
        and p.status = 'completed'
        and p.amount = v_tx.amount_cents::numeric / 100
    ) then
      raise exception 'Successful ledger has no matching accounting settlement; manual reconciliation required'
        using errcode = '23514';
    end if;
    if v_tx.kind in ('subscription', 'subscription_checkout') and (
      not exists (
        select 1 from public.subscription_payments sp
        where sp.business_id = v_tx.business_id
          and sp.provider = 'paystack'
          and sp.provider_payment_id = p_reference
          and sp.amount_cents = v_tx.amount_cents
          and sp.status = 'successful'
      ) or not exists (
        select 1 from public.business_subscriptions bs
        where bs.business_id = v_tx.business_id
      )
    ) then
      raise exception 'Successful subscription ledger lacks receipt or subscription; reconciliation required'
        using errcode = '23514';
    end if;
    if v_tx.kind = 'invoice' and not exists (
      select 1 from public.invoices i
      where i.id = (v_tx.metadata->>'invoice_id')::uuid
        and i.business_id = v_tx.business_id
        and coalesce(i.amount_paid, 0) >= v_tx.amount_cents::numeric / 100
    ) then
      raise exception 'Successful invoice ledger lacks invoice allocation; manual reconciliation required'
        using errcode = '23514';
    end if;
    return jsonb_build_object('status', 'already_settled', 'reference', p_reference);
  end if;
  if v_tx.status not in ('pending', 'processing') then
    raise exception 'Transaction is terminal and requires manual reconciliation' using errcode = '23514';
  end if;

  v_paid_at := coalesce(p_paid_at, now());
  -- Never allow arbitrary provider JSON to override checkout attribution or pricing.
  v_provider_metadata := jsonb_build_object(
    'paystack_status', 'success',
    'provider_amount', p_gross_amount_cents,
    'provider_requested_amount', p_requested_amount_cents,
    'provider_currency', p_currency,
    'paystack_channel', left(coalesce(p_provider_metadata->>'channel', ''), 80),
    'gateway_response', left(coalesce(p_provider_metadata->>'gateway_response', ''), 240),
    'fees', p_provider_metadata->'fees',
    'verification_source', left(coalesce(p_provider_metadata->>'source', 'provider_verified'), 40)
  );

  if v_tx.kind in ('subscription', 'subscription_checkout') then
    v_cycle := v_tx.billing_cycle;
    v_plan := v_tx.plan_code;
    if v_cycle not in ('monthly', 'yearly') or v_plan is null or length(v_plan) = 0 then
      raise exception 'Payment ledger lacks a valid subscription plan' using errcode = '23514';
    end if;

    v_plan_name := case v_plan
      when 'starter' then 'Starter' when 'team' then 'Team'
      when 'business' then 'Business' when 'pro' then 'Pro'
      when 'scale' then 'Scale' else v_plan end;
    v_base_amount := coalesce(
      nullif(v_tx.metadata->>'base_amount_cents', '')::integer,
      v_tx.amount_cents
    );
    if v_base_amount <= 0 or v_base_amount > v_tx.amount_cents then
      raise exception 'Invalid base subscription price in ledger' using errcode = '23514';
    end if;

    insert into public.business_subscriptions (
      business_id, provider, plan_code, plan_name, status, billing_cycle,
      amount_cents, currency, start_date, next_billing_date,
      trial_ends_at, cancel_at_period_end, cancelled_at, last_payment_reference, updated_at
    ) values (
      v_tx.business_id, 'paystack', v_plan, v_plan_name, 'active', v_cycle,
      v_base_amount, v_tx.currency, v_paid_at,
      case when v_cycle = 'yearly' then v_paid_at + interval '1 year'
           else v_paid_at + interval '1 month' end,
      null, false, null, p_reference, now()
    )
    on conflict (business_id) do update set
      provider = excluded.provider,
      plan_code = excluded.plan_code,
      plan_name = excluded.plan_name,
      status = 'active',
      billing_cycle = excluded.billing_cycle,
      amount_cents = excluded.amount_cents,
      currency = excluded.currency,
      start_date = excluded.start_date,
      next_billing_date = excluded.next_billing_date,
      trial_ends_at = null,
      cancel_at_period_end = false,
      cancelled_at = null,
      last_payment_reference = excluded.last_payment_reference,
      updated_at = now()
    -- A delayed older successful payment must not downgrade a newer plan.
    where public.business_subscriptions.start_date <= excluded.start_date
    returning id into v_subscription_id;

    -- A newer purchase may already own the active subscription, but this
    -- historical payment still needs its own idempotent receipt/accounting.
    if v_subscription_id is null then
      select id into v_subscription_id from public.business_subscriptions
       where business_id = v_tx.business_id;
      if v_subscription_id is null then
        raise exception 'Could not resolve subscription after serialized payment'
          using errcode = '23514';
      end if;
    end if;

    insert into public.subscription_payments (
      business_id, subscription_id, provider, provider_payment_id,
      amount_cents, currency, status, description, paid_at
    ) values (
      v_tx.business_id, v_subscription_id, 'paystack', p_reference,
      v_tx.amount_cents, v_tx.currency, 'successful',
      v_plan_name || ' plan (' || v_cycle || ')', v_paid_at
    )
    on conflict (provider, provider_payment_id)
      where provider = 'paystack' and provider_payment_id is not null
    do nothing;

    -- ON CONFLICT DO NOTHING prevents duplicate rows; it does NOT establish
    -- that a pre-existing receipt credits this business and this amount.
    if not exists (
      select 1 from public.subscription_payments sp
      where sp.provider = 'paystack'
        and sp.provider_payment_id = p_reference
        and sp.business_id = v_tx.business_id
        and sp.amount_cents = v_tx.amount_cents
        and sp.currency = v_tx.currency
        and sp.status = 'successful'
    ) then
      raise exception 'Conflicting Paystack receipt already exists; reconciliation required'
        using errcode = '23514';
    end if;
  else
    if coalesce(v_tx.metadata->>'invoice_id', '') = '' then
      raise exception 'Invoice payment ledger has no invoice ID' using errcode = '23514';
    end if;
    v_invoice_id := (v_tx.metadata->>'invoice_id')::uuid;
    select * into v_invoice from public.invoices
      where id = v_invoice_id and business_id = v_tx.business_id
      for update;
    if not found or v_invoice.status = 'cancelled' then
      raise exception 'Invoice is unavailable or cancelled' using errcode = '23514';
    end if;

    if v_invoice.currency is not null and v_invoice.currency <> v_tx.currency then
      raise exception 'Invoice currency does not match ledger' using errcode = '23514';
    end if;
    v_new_paid := coalesce(v_invoice.amount_paid, 0) + v_tx.amount_cents::numeric / 100;
    if v_new_paid > v_invoice.total + 0.01 then
      raise exception 'Verified payment exceeds invoice remaining balance; reconcile manually'
        using errcode = '23514';
    end if;
    v_balance := greatest(0, v_invoice.total - v_new_paid);
    update public.invoices set
      amount_paid = v_new_paid,
      balance = v_balance,
      -- invoices_status_check does not permit "partially_paid".
      status = case when v_balance <= 0.01 then 'paid' else 'sent' end,
      updated_at = now()
      where id = v_invoice_id and business_id = v_tx.business_id;
  end if;

  -- Existing payments_type_check permits "income", NOT "receive"; and
  -- payments_payment_type_check permits "receive", NOT "invoice".
  insert into public.payments (
    business_id, date, amount, type, method, description, reference, status,
    allocation_status, invoice_id, provider, currency, provider_reference,
    payment_type, payment_method, idempotency_key
  ) values (
    v_tx.business_id, v_paid_at::date, v_tx.amount_cents::numeric / 100,
    'income', 'paystack',
    case when v_tx.kind = 'invoice' then 'Paystack invoice payment' else 'Paystack subscription payment' end,
    p_reference, 'completed',
    case when v_tx.kind = 'invoice' then 'allocated' else 'unallocated' end,
    v_invoice_id, 'paystack', v_tx.currency, p_reference,
    'receive', 'paystack', 'paystack:' || p_reference
  )
  on conflict (business_id, idempotency_key)
    where idempotency_key is not null
  do nothing;

  -- Do not mark the payment ledger successful merely because a conflicting
  -- accounting idempotency key already exists. Require a matching durable row.
  if not exists (
    select 1 from public.payments p
    where p.business_id = v_tx.business_id
      and p.idempotency_key = 'paystack:' || p_reference
      and p.provider = 'paystack'
      and p.provider_reference = p_reference
      and p.currency = v_tx.currency
      and p.amount = v_tx.amount_cents::numeric / 100
      and p.invoice_id is not distinct from v_invoice_id
      and p.type = 'income'
      and p.payment_type = 'receive'
      and p.status = 'completed'
  ) then
    raise exception 'Conflicting Paystack accounting entry already exists; reconciliation required'
      using errcode = '23514';
  end if;

  -- Only after every dependent write succeeds may the ledger become "success".
  update public.payment_transactions
     set status = 'success',
         verified_at = now(),
         paid_at = v_paid_at,
         metadata = coalesce(v_tx.metadata, '{}'::jsonb) || v_provider_metadata,
         updated_at = now()
   where id = v_tx.id;

  return jsonb_build_object(
    'status', 'settled', 'reference', p_reference, 'kind', v_tx.kind
  );
end
$function$;

-- A service-role-only, privileged RPC. A public SECURITY DEFINER function
-- otherwise inherits EXECUTE for PUBLIC and bypasses all tenant RLS.
revoke all on function public.settle_verified_paystack_payment(
  text, bigint, bigint, text, timestamptz, jsonb
) from public, anon, authenticated;
grant execute on function public.settle_verified_paystack_payment(
  text, bigint, bigint, text, timestamptz, jsonb
) to service_role;

comment on function public.settle_verified_paystack_payment(
  text, bigint, bigint, text, timestamptz, jsonb
) is 'Service-role-only atomic settlement after independent Paystack verification; never callable by user roles.';
