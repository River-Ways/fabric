-- LOCAL/STAGING ONLY. Reversible settlement verification. Never run as production smoke.
-- Assumes full migrations including 20261021000500 and 20261021001500.
\set ON_ERROR_STOP on
begin;

do $$
declare
  v_business uuid := 'aaaacccc-0000-4000-8000-000000000001';
  v_invoice_id uuid := 'aaaacccc-0000-4000-8000-000000000002';
  v_sub_ref text := 'atomic-closeout-test-sub-20261021';
  v_inv_ref text := 'atomic-closeout-test-inv-20261021';
  v_paid numeric;
  v_balance numeric;
  v_count integer;
  v_state text;
  v_result jsonb;
begin
  if has_function_privilege('anon',
      'public.settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)',
      'execute') then
    raise exception 'Anonymous role must never execute settlement RPC';
  end if;
  if has_function_privilege('authenticated',
      'public.settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)',
      'execute') then
    raise exception 'Authenticated role must never execute settlement RPC';
  end if;
  if not has_function_privilege('service_role',
      'public.settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)',
      'execute') then
    raise exception 'Service role must be able to execute settlement RPC';
  end if;

  insert into public.businesses(id,name)
    values (v_business,'Atomic settlement rollback fixture')
    on conflict (id) do nothing;

  insert into public.payment_transactions (
    business_id,provider,provider_reference,status,kind,plan_code,billing_cycle,
    amount_cents,currency,metadata
  ) values (
    v_business,'paystack',v_sub_ref,'pending','subscription_checkout',
    'starter','monthly',10750,'NGN',
    '{"base_amount_cents":10000,"tax_amount_cents":750,"attribution":{"source":"test"}}'::jsonb
  );

  begin
    perform public.settle_verified_paystack_payment(
      v_sub_ref, 10000, 11500, 'NGN', now(),
      '{"source":"webhook","fees":750}'::jsonb
    );
    raise exception 'Underpayment mismatch incorrectly accepted';
  exception when check_violation then null;
  end;
  select status into v_state from public.payment_transactions
    where provider='paystack' and provider_reference=v_sub_ref;
  if v_state <> 'pending' then raise exception 'Mismatch altered ledger'; end if;

  v_result := public.settle_verified_paystack_payment(
    v_sub_ref, 10750, 11500, 'NGN', now(),
    '{"source":"webhook","fees":750}'::jsonb
  );
  if v_result->>'status' <> 'settled' then raise exception 'Subscription did not settle'; end if;
  v_result := public.settle_verified_paystack_payment(
    v_sub_ref, 10750, 11500, 'NGN', now(),
    '{"source":"browser_return"}'::jsonb
  );
  if v_result->>'status' <> 'already_settled' then raise exception 'Replay not idempotent'; end if;

  select count(*) into v_count from public.subscription_payments
    where provider='paystack' and provider_payment_id=v_sub_ref;
  if v_count <> 1 then raise exception 'Duplicate subscription receipt'; end if;
  select count(*) into v_count from public.payments
    where provider='paystack' and provider_reference=v_sub_ref
      and type='income' and payment_type='receive';
  if v_count <> 1 then raise exception 'Subscription accounting invalid or duplicate'; end if;
  select count(*) into v_count from public.business_subscriptions
    where business_id=v_business and plan_code='starter' and status='active'
      and amount_cents=10000;
  if v_count <> 1 then raise exception 'Subscription activation or base price incorrect'; end if;
  select count(*) into v_count from public.payment_transactions
    where provider='paystack' and provider_reference=v_sub_ref
      and status='success' and metadata#>>'{attribution,source}'='test';
  if v_count <> 1 then raise exception 'Ledger success or attribution lost'; end if;

  insert into public.invoices (
    id,business_id,client_name,subtotal,tax,total,status,currency,amount_paid,balance
  ) values (
    v_invoice_id,v_business,'Test Client',100,0,100,'sent','NGN',0,100
  );
  insert into public.payment_transactions (
    business_id,provider,provider_reference,status,kind,
    amount_cents,currency,metadata
  ) values (
    v_business,'paystack',v_inv_ref,'pending','invoice',
    5000,'NGN',jsonb_build_object('invoice_id',v_invoice_id)
  );

  perform public.settle_verified_paystack_payment(
    v_inv_ref,5000,5200,'NGN',now(),'{"source":"webhook","fees":200}'::jsonb
  );
  select amount_paid,balance,status into v_paid,v_balance,v_state
  from public.invoices where id=v_invoice_id;
  if v_paid <> 50 or v_balance <> 50 or v_state <> 'sent' then
    raise exception 'Partial invoice settlement incorrect (% / % / %)', v_paid,v_balance,v_state;
  end if;
  perform public.settle_verified_paystack_payment(
    v_inv_ref,5000,5200,'NGN',now(),'{"source":"browser_return"}'::jsonb
  );
  select amount_paid into v_paid from public.invoices where id=v_invoice_id;
  if v_paid <> 50 then raise exception 'Invoice was double-counted'; end if;

  select count(*) into v_count from public.payments
   where provider='paystack' and provider_reference=v_inv_ref
    and type='income' and payment_type='receive';
  if v_count <> 1 then raise exception 'Invoice accounting missing or duplicated'; end if;

  raise notice 'ATOMIC PAYSTACK SETTLEMENT LOCAL TEST PASS';
end $$;

rollback;
