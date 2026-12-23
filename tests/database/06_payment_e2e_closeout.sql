-- Payment closeout: E2E/test classification and separated totals.
--
-- Runs against the FULL migration chain (like 04_rls_attack_suite.sql), so it
-- exercises the real canonical ledger, the real is_riverways_admin() gate and
-- the real business/staff shapes. Locks the closeout contract:
--   * automated E2E/test rows are tagged, retained, and excluded from
--     production funnels and revenue;
--   * the closeout report separates production / E2E / failed-abandoned /
--     reconciled / unresolved totals;
--   * classification requires POSITIVE evidence (never inferred).
\set ON_ERROR_STOP on

-- Live Supabase's `staff` carries an `is_active` flag several late migrations
-- assume. The bare-postgres migration chain does not always reach the ALTER
-- (unrelated upstream breakage), so ensure it here exactly as production has
-- it, keeping this suite focused on the payment closeout contract.
alter table public.staff add column if not exists is_active boolean default true;

-- ---------------------------------------------------------------- fixtures
-- Fixed identities so the script is re-runnable.
\set genuine_business 'aaaa0000-0000-4000-8000-00000000aa01'
\set e2e_business     'aaaa0000-0000-4000-8000-00000000aa02'
\set owner_user       'aaaa0000-0000-4000-8000-00000000bb01'
\set e2e_user         'aaaa0000-0000-4000-8000-00000000bb02'
\set admin_user       'aaaa0000-0000-4000-8000-00000000cc01'

delete from public.payment_transactions where provider_reference like 'closeout_%';
delete from public.staff where user_id in (:'owner_user'::uuid, :'e2e_user'::uuid);
delete from public.businesses where id in (:'genuine_business'::uuid, :'e2e_business'::uuid);

insert into public.businesses (id, name) values
  (:'genuine_business'::uuid, 'Closeout Genuine Customer Ltd'),
  (:'e2e_business'::uuid, 'Avenize E2E closeout fixture')
on conflict (id) do nothing;

insert into public.staff (user_id, business_id, name, email, role, active) values
  (:'owner_user'::uuid, :'genuine_business'::uuid, 'Genuine Owner', 'closeout-owner@riverways.test', 'owner', true),
  (:'e2e_user'::uuid,   :'e2e_business'::uuid,     'E2E Owner',     'closeout-e2e@riverways.test',   'owner', true)
on conflict do nothing;

insert into auth.users (id, email) values
  (:'admin_user'::uuid, 'closeout-admin@riverways.test')
on conflict (id) do nothing;
-- Platform authority now comes from a scoped grant, not the deprecated
-- allowlist. A row in riverways_admins after the 2026-12-23 migration grants
-- nothing, by design: there is exactly one source of authority.
insert into public.platform_employees
  (work_email, user_id, full_name, employment_status, onboarding_status)
values
  ('closeout-admin@riverways.test', :'admin_user'::uuid, 'Closeout Admin', 'active', 'complete')
on conflict (work_email) do nothing;
insert into public.platform_permission_grants
  (employee_id, scope_key, granted_by_email, reason)
select pe.id, 'platform.owner', 'system:closeout-fixture', 'Closeout fixture administrator'
from public.platform_employees pe
where pe.work_email = 'closeout-admin@riverways.test'
on conflict do nothing;

-- Production customer: fully reconciled (ledger = base+tax = requested, evidence present).
insert into public.payment_transactions
  (business_id, provider_reference, status, amount_cents, currency, kind, plan_code, billing_cycle, metadata)
values
  (:'genuine_business'::uuid,'closeout_prod_ok','success',1602625,'NGN','subscription_checkout','business','yearly',
   '{"base_amount_cents":1490814,"tax_amount_cents":111811,"total_amount_cents":1602625,"provider_amount":1615000,"provider_requested_amount":1602625,"fees":14375,"paystack_status":"success","payer_email":"christopher.martinez@gmail.com"}'),
  (:'genuine_business'::uuid,'closeout_prod_unevidenced','success',15000,'NGN','subscription_checkout','starter','monthly',
   '{"base_amount_cents":13953,"tax_amount_cents":1047,"total_amount_cents":15000,"paystack_status":"success","payer_email":"richard.johnson@yahoo.com"}'),
  (:'genuine_business'::uuid,'closeout_prod_failed','failed',48000,'NGN','subscription_checkout','team','monthly',
   '{"paystack_status":"abandoned","payer_email":"real.customer@company.ng"}'),
  (:'genuine_business'::uuid,'closeout_prod_stuck','processing',15000,'NGN','subscription_checkout','starter','monthly',
   '{"payer_email":"another.customer@gmail.com"}'),
  -- Automated E2E/test rows (reserved example.com identities / explicit flag).
  (:'e2e_business'::uuid,'closeout_e2e_1','success',15000,'NGN','subscription_checkout','starter','monthly',
   '{"test":true,"source":"production_e2e","payer_email":"e2e-1758800001@example.com"}'),
  (:'e2e_business'::uuid,'closeout_e2e_2','success',15000,'NGN','subscription_checkout','starter','monthly',
   '{"test":true,"source":"production_e2e","payer_email":"e2e-1758800002@example.com"}'),
  (:'e2e_business'::uuid,'closeout_e2e_3','failed',48000,'NGN','subscription_checkout','team','monthly',
   '{"test":true,"source":"production_e2e","payer_email":"e2e-1758800003@example.com","paystack_status":"abandoned"}');

-- ---------------------------------------------------- classifier evidence
do $$
begin
  if public.payment_is_e2e_test('{"payer_email":"e2e-9@example.com"}') is not true then
    raise exception 'reserved example.com identity must classify as test';
  end if;
  if public.payment_is_e2e_test('{"test":true}') is not true then
    raise exception 'explicit test flag must classify as test';
  end if;
  if public.payment_is_e2e_test('{"source":"production_e2e"}') is not true then
    raise exception 'production_e2e source must classify as test';
  end if;
  if public.payment_is_e2e_test('{"payer_email":"person@gmail.com"}') is not false then
    raise exception 'genuine identity must NOT classify as test';
  end if;
  if public.payment_is_e2e_test('{}') is not false then
    raise exception 'absence of evidence must NOT be inferred as test';
  end if;
  raise notice 'payment E2E classifier assertions PASS';
end $$;

-- ------------------------------------------- separated closeout totals
select set_config('request.jwt.claims', json_build_object('sub', :'admin_user')::text, false);
do $$
declare
  j jsonb;
  n integer;
begin
  j := public.payment_closeout_report(90);
  if j->>'authorized' <> 'true' then
    raise exception 'riverways admin should be authorized, got %', j->>'authorized';
  end if;
  if (j#>>'{buckets,e2e_test_transactions,count}')::int <> 3 then
    raise exception 'expected 3 E2E/test transactions, got %', j#>>'{buckets,e2e_test_transactions,count}';
  end if;
  if (j#>>'{buckets,production_customer_transactions,count}')::int < 3 then
    raise exception 'expected >=3 production transactions, got %', j#>>'{buckets,production_customer_transactions,count}';
  end if;
  if (j#>>'{buckets,failed_abandoned_transactions,count}')::int < 1 then
    raise exception 'expected >=1 failed/abandoned production transaction, got %',
      j#>>'{buckets,failed_abandoned_transactions,count}';
  end if;
  if (j#>>'{buckets,successfully_reconciled_transactions,count}')::int < 1 then
    raise exception 'expected >=1 reconciled production transaction, got %',
      j#>>'{buckets,successfully_reconciled_transactions,count}';
  end if;
  if (j#>>'{buckets,genuinely_unresolved_transactions,count}')::int < 1 then
    raise exception 'expected >=1 genuinely unresolved production transaction, got %',
      j#>>'{buckets,genuinely_unresolved_transactions,count}';
  end if;
  -- The E2E split is exactly the fixture value and never customer revenue.
  if (j#>>'{buckets,e2e_test_transactions,value}')::numeric <> 780.0 then
    raise exception 'expected E2E value 780.00, got %', j#>>'{buckets,e2e_test_transactions,value}';
  end if;
  -- E2E rows are retained and tagged (never deleted to make a dashboard green).
  select count(*) into n from public.payment_transactions
   where provider_reference like 'closeout_e2e_%' and metadata->>'test' = 'true';
  if n <> 3 then
    raise exception 'E2E ledger rows must be retained and tagged, found %', n;
  end if;
  raise notice 'payment closeout totals assertions PASS';
end $$;

-- ----------------------------------- production metrics exclude E2E rows
select set_config('closeout.genuine_business', :'genuine_business', false);
select set_config('closeout.e2e_business', :'e2e_business', false);
select set_config('request.jwt.claims', json_build_object('sub', :'owner_user')::text, false);
do $$
declare f jsonb; a jsonb; v_business uuid := current_setting('closeout.genuine_business')::uuid;
begin
  f := public.payment_funnel_summary(v_business, 90);
  if f->>'authorized' <> 'true' then
    raise exception 'member should be authorized for their own funnel';
  end if;
  if (f->>'test_checkouts')::int <> 0 then
    raise exception 'genuine business funnel must show 0 test checkouts, got %', f->>'test_checkouts';
  end if;
  a := public.attribution_revenue(v_business);
  if (a->'totals'->>'test_checkouts')::int <> 0 then
    raise exception 'attribution revenue must exclude E2E rows, got %', a->'totals'->>'test_checkouts';
  end if;
  raise notice 'production metric exclusion assertions PASS';
end $$;

-- The E2E business's own funnel counts its rows as TEST, not production demand.
select set_config('request.jwt.claims', json_build_object('sub', :'e2e_user')::text, false);
do $$
declare f jsonb; v_business uuid := current_setting('closeout.e2e_business')::uuid;
begin
  f := public.payment_funnel_summary(v_business, 90);
  if (f->>'total_checkouts')::int <> 0 then
    raise exception 'E2E business production funnel must be empty, got %', f->>'total_checkouts';
  end if;
  if (f->>'test_checkouts')::int <> 3 then
    raise exception 'expected 3 E2E checkouts split out, got %', f->>'test_checkouts';
  end if;
  raise notice 'E2E funnel split assertions PASS';
end $$;

select 'PAYMENT E2E CLOSEOUT SUITE PASS' as result;
