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


-- Force an accounting-table exception after the RPC has attempted the
-- subscription update and receipt insert; the entire ledger must remain pending.
create or replace function pg_temp.reject_atomic_accounting_fixture()
returns trigger language plpgsql as $$
begin
  if new.reference = 'atomic-closeout-test-force-rollback-20261021' then
    raise exception 'intentional atomic accounting rejection';
  end if;
  return new;
end
$$;
create trigger reject_atomic_accounting_fixture
before insert on public.payments for each row
execute function pg_temp.reject_atomic_accounting_fixture();

do $$
declare
  v_business uuid := 'aaaacccc-0000-4000-8000-000000000001';
  v_reference text := 'atomic-closeout-test-force-rollback-20261021';
  v_count integer;
  v_status text;
  v_previous_reference text;
begin
  select last_payment_reference into v_previous_reference
    from public.business_subscriptions where business_id=v_business;
  insert into public.payment_transactions (
    business_id,provider,provider_reference,status,kind,plan_code,billing_cycle,
    amount_cents,currency,metadata
  ) values (
    v_business,'paystack',v_reference,'pending','subscription_checkout',
    'team','monthly',10750,'NGN','{"base_amount_cents":10000}'::jsonb
  );

  begin
    perform public.settle_verified_paystack_payment(
      v_reference,10750,11000,'NGN',now(),'{"source":"webhook"}'::jsonb
    );
    raise exception 'expected injected failure did not occur';
  exception when raise_exception then
    if sqlerrm <> 'intentional atomic accounting rejection' then
      raise exception 'Incorrect rollback exception: %',sqlerrm;
    end if;
  end;

  select status into v_status from public.payment_transactions
    where provider='paystack' and provider_reference=v_reference;
  if v_status <> 'pending' then
    raise exception 'Atomic rollback failed: ledger status is %',v_status;
  end if;
  select count(*) into v_count from public.subscription_payments
    where provider='paystack' and provider_payment_id=v_reference;
  if v_count <> 0 then raise exception 'Partial subscription receipt survived rollback'; end if;
  select count(*) into v_count from public.payments
    where provider='paystack' and provider_reference=v_reference;
  if v_count <> 0 then raise exception 'Partial accounting survived rollback'; end if;
  select count(*) into v_count from public.business_subscriptions
    where business_id=v_business and last_payment_reference=v_previous_reference;
  if v_count <> 1 then
    raise exception 'Prior active subscription was mutated by aborted settlement';
  end if;
  raise notice 'ATOMIC FAILURE ROLLBACK LOCAL TEST PASS';
end $$;

drop trigger reject_atomic_accounting_fixture on public.payments;


-- Conflicting idempotency-key data must never silently succeed just because
-- ON CONFLICT DO NOTHING sees an already-used accounting key.
do $$
declare
  v_business uuid := 'aaaacccc-0000-4000-8000-000000000001';
  v_reference text := 'atomic-closeout-test-conflicting-accounting-20261021';
  v_status text;
  v_count int;
begin
  insert into public.payment_transactions (
    business_id,provider,provider_reference,status,kind,plan_code,
    billing_cycle,amount_cents,currency,metadata
  ) values (
    v_business,'paystack',v_reference,'pending','subscription_checkout',
    'team','monthly',10750,'NGN','{"base_amount_cents":10000}'::jsonb
  );

  insert into public.payments(
    business_id,date,amount,type,method,payment_method,payment_type,
    description,reference,status,allocation_status,provider,currency,
    provider_reference,idempotency_key
  ) values (
    v_business,current_date,1,'income','paystack','paystack','receive',
    'Intentionally conflicting fixture',v_reference,'completed','unallocated',
    'paystack','NGN',v_reference,'paystack:'||v_reference
  );

  begin
    perform public.settle_verified_paystack_payment(
      v_reference,10750,11000,'NGN',now(),'{"source":"webhook"}'::jsonb
    );
    raise exception 'Incorrectly accepted mismatched accounting receipt';
  exception when check_violation then null;
  end;

  select status into v_status from public.payment_transactions
   where provider='paystack' and provider_reference=v_reference;
  if v_status <> 'pending' then
    raise exception 'Conflicting accounting row incorrectly finalized ledger';
  end if;
  select count(*) into v_count from public.subscription_payments
   where provider='paystack' and provider_payment_id=v_reference;
  if v_count <> 0 then
    raise exception 'Receipt should have rolled back after conflicting accounting row';
  end if;
  raise notice 'CONFLICTING ACCOUNTING REPLAY TEST PASS';
end $$;

rollback;
