-- CI/STAGING ONLY: never run on the production Supabase database.
-- Replays, provider ACL, pricing mismatches and accounting rollback must pass
-- on a disposable database with all migrations applied in order.
\set ON_ERROR_STOP on
begin;

do $$
declare
  v_business uuid := 'aaddbbee-0000-4000-8000-000000000001';
  v_ref text := 'txn_avenize_paddle_atomic_fixture';
  v_result jsonb;
  v_status text;
  v_count int;
begin
  if has_function_privilege('anon',
    'public.settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamptz,text,text,timestamptz)', 'EXECUTE')
    or has_function_privilege('authenticated',
    'public.settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamptz,text,text,timestamptz)', 'EXECUTE')
  then raise exception 'Browser roles must never settle Paddle transactions'; end if;
  if not has_function_privilege('service_role',
    'public.settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamptz,text,text,timestamptz)', 'EXECUTE')
  then raise exception 'Service role requires settlement permission'; end if;

  insert into public.businesses(id,name)
    values(v_business,'Paddle atomic settlement CI fixture')
    on conflict (id) do nothing;

  insert into public.payment_transactions(
    business_id,provider,provider_reference,kind,status,plan_code,billing_cycle,
    currency,amount_cents,metadata
  ) values(
    v_business,'paddle',v_ref,'subscription_checkout','processing','team','monthly',
    'USD',null,jsonb_build_object('paddle_price_id','pri_avenize_test_month',
      'expected_price_cents',10000,'internal_reference','avz_paddle_ci')
  );

  begin
    perform public.settle_verified_paddle_subscription(
      v_ref,'pri_WRONG',10000,0,750,10750,now(),'sub_test','ctm_test',null
    );
    raise exception 'Expected price mismatch was accepted';
  exception when check_violation then null;
  end;

  select status into v_status from public.payment_transactions
    where provider='paddle' and provider_reference=v_ref;
  if v_status <> 'processing' then raise exception 'Price mismatch changed ledger'; end if;

  v_result := public.settle_verified_paddle_subscription(
    v_ref,'pri_avenize_test_month',10000,0,750,10750,now(),'sub_test','ctm_test',null
  );
  if v_result->>'status' <> 'settled' then
    raise exception 'Paddle atomic settlement did not commit: %',v_result;
  end if;
  v_result := public.settle_verified_paddle_subscription(
    v_ref,'pri_avenize_test_month',10000,0,750,10750,now(),'sub_test','ctm_test',null
  );
  if v_result->>'status' <> 'already_settled' then
    raise exception 'Paddle replay not idempotent: %',v_result;
  end if;
  select count(*) into v_count from public.subscription_payments
    where business_id=v_business and provider='paddle' and provider_payment_id=v_ref
      and amount_cents=10750 and currency='USD' and status='successful';
  if v_count <> 1 then raise exception 'Paddle subscription receipt count was %',v_count; end if;
  select count(*) into v_count from public.payments
    where business_id=v_business and provider='paddle' and provider_reference=v_ref
      and amount=107.50 and type='income' and payment_type='receive';
  if v_count <> 1 then raise exception 'Paddle accounting entry count was %',v_count; end if;
  select count(*) into v_count from public.business_subscriptions
    where business_id=v_business and provider='paddle' and plan_code='team'
      and amount_cents=10000 and status='active';
  if v_count <> 1 then raise exception 'Paddle subscription activation missing'; end if;
  select count(*) into v_count from public.payment_transactions
    where business_id=v_business and provider_reference=v_ref and status='success';
  if v_count <> 1 then raise exception 'Paddle paid ledger missing'; end if;

  raise notice 'PADDLE SUCCESS REPLAY AND ACL LOCAL TEST PASS';
end $$;

-- Force an exception at the final accounting write, after subscription and
-- receipt operations. A successful transaction must leave NO partial records.
create or replace function pg_temp.reject_paddle_accounting_fixture()
returns trigger language plpgsql as $$
begin
  if new.provider_reference = 'txn_paddle_forced_accounting_rejection' then
    raise exception 'intentional paddle accounting rollback';
  end if;
  return new;
end
$$;
create trigger reject_paddle_accounting_fixture
before insert on public.payments for each row
execute function pg_temp.reject_paddle_accounting_fixture();

do $$
declare
  v_business uuid := 'aaddbbee-0000-4000-8000-000000000001';
  v_ref text := 'txn_paddle_forced_accounting_rejection';
  v_status text;
  v_count int;
  v_old_ref text;
begin
  select last_payment_reference into v_old_ref
    from public.business_subscriptions where business_id=v_business;
  insert into public.payment_transactions(
    business_id,provider,provider_reference,kind,status,plan_code,billing_cycle,
    currency,metadata
  ) values(
    v_business,'paddle',v_ref,'subscription_checkout','processing','scale','monthly',
    'USD',jsonb_build_object('paddle_price_id','pri_other_month',
      'expected_price_cents',10000,'internal_reference','avz_paddle_test')
  );
  begin
    perform public.settle_verified_paddle_subscription(
      v_ref,'pri_other_month',10000,0,750,10750,now(),'sub_other','ctm_other',null
    );
    raise exception 'Expected accounting failure did not occur';
  exception when raise_exception then
    if sqlerrm <> 'intentional paddle accounting rollback' then
      raise exception 'Unexpected error instead of accounting rollback: %',sqlerrm;
    end if;
  end;
  select status into v_status from public.payment_transactions
    where provider='paddle' and provider_reference=v_ref;
  if v_status <> 'processing' then
    raise exception 'Paddle ledger incorrectly finalized after failed accounting';
  end if;
  select count(*) into v_count from public.subscription_payments
    where provider='paddle' and provider_payment_id=v_ref;
  if v_count <> 0 then raise exception 'Receipt escaped Paddle rollback'; end if;
  select count(*) into v_count from public.business_subscriptions
    where business_id=v_business and last_payment_reference=v_old_ref;
  if v_count <> 1 then raise exception 'Previous subscription overwritten during rollback'; end if;
  raise notice 'PADDLE TRANSACTION FAILURE ROLLBACK LOCAL TEST PASS';
end $$;

drop trigger reject_paddle_accounting_fixture on public.payments;

-- An older signed lifecycle event must never overwrite a newer provider state.
do $$
declare
  v_business uuid := 'aaddbbee-0000-4000-8000-000000000001';
  v_later timestamptz := now() + interval '5 minutes';
  v_earlier timestamptz := now() + interval '1 minute';
  v_result jsonb;
  v_status text;
begin
  if has_function_privilege('authenticated',
    'public.apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamptz,timestamptz,timestamptz)',
    'EXECUTE')
  then raise exception 'Browser role can alter Paddle subscription state'; end if;
  v_result := public.apply_verified_paddle_lifecycle(
    v_business,'sub_test','past_due',false,null,null,v_later
  );
  if v_result->>'status' <> 'updated' then
    raise exception 'Current Paddle status not applied: %',v_result;
  end if;
  v_result := public.apply_verified_paddle_lifecycle(
    v_business,'sub_test','cancelled',true,v_earlier,null,v_earlier
  );
  if v_result->>'status' <> 'ignored' then
    raise exception 'Stale lifecycle event should be ignored: %',v_result;
  end if;
  select status into v_status from public.business_subscriptions
    where business_id=v_business;
  if v_status <> 'past_due' then
    raise exception 'Older cancellation reverted newer Paddle subscription state';
  end if;
  raise notice 'PADDLE LIFECYCLE MONOTONICITY TEST PASS';
end $$;

rollback;
