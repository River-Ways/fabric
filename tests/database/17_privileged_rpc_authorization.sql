-- Privileged RPC caller-claim matrix.
-- Run only against a disposable database after the full migration replay:
--   psql -v ON_ERROR_STOP=1 -f tests/database/17_privileged_rpc_authorization.sql
-- The transaction rolls back all fixtures and probe writes.

\set ON_ERROR_STOP on
begin;

insert into public.organizations (id, name)
values ('7a000000-0000-4000-8000-000000000001', 'RPC Auth Test Org')
on conflict (id) do nothing;

insert into public.businesses (id, name, organization_id)
values ('7b000000-0000-4000-8000-000000000001', 'RPC Auth Test Business',
        '7a000000-0000-4000-8000-000000000001')
on conflict (id) do nothing;

insert into auth.users (id, email)
values
  ('7d000000-0000-4000-8000-000000000001', 'rpc-auth-member@example.invalid'),
  ('7d000000-0000-4000-8000-000000000003', 'rpc-auth-inactive@example.invalid')
on conflict (id) do nothing;

insert into public.staff (id, business_id, user_id, name, email, role, active, is_active)
values ('7c000000-0000-4000-8000-000000000001',
        '7b000000-0000-4000-8000-000000000001',
        '7d000000-0000-4000-8000-000000000001',
        'RPC Auth Member', 'rpc-auth-member@example.invalid', 'owner', true, true)
on conflict (id) do nothing;

insert into public.staff (id, business_id, user_id, name, email, role, active, is_active)
values ('7c000000-0000-4000-8000-000000000002',
        '7b000000-0000-4000-8000-000000000001',
        '7d000000-0000-4000-8000-000000000003',
        'RPC Auth Inactive Member', 'rpc-auth-inactive@example.invalid', 'owner', false, false)
on conflict (id) do nothing;

insert into public.payment_transactions
  (business_id, provider, provider_reference, kind, plan_code, billing_cycle,
   amount_cents, currency, status, verified_at, paid_at, metadata)
values
  ('7b000000-0000-4000-8000-000000000001', 'paystack', 'rpc-auth-settle-denied',
   'subscription_checkout', 'starter', 'monthly', 10000, 'NGN', 'pending', null, null, '{}'::jsonb),
  ('7b000000-0000-4000-8000-000000000001', 'paystack', 'rpc-auth-refund-denied',
   'subscription_checkout', 'starter', 'monthly', 10000, 'NGN', 'success', now(), now(), '{}'::jsonb)
on conflict (provider, provider_reference) do nothing;

set local role service_role;

do $matrix$
declare
  v_business uuid := '7b000000-0000-4000-8000-000000000001';
  v_member uuid := '7d000000-0000-4000-8000-000000000001';
  v_nonmember uuid := '7d000000-0000-4000-8000-000000000002';
  v_before bigint;
  v_after bigint;
  v_definition text;
  v_proc regprocedure;
begin
  -- The four entry points must all delegate to the same authorization contract.
  foreach v_proc in array array[
    'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure,
    'public.claim_purchase_conversion(uuid,text,text,text,bigint,text,text)'::regprocedure,
    'public.settle_payment(text,text,timestamptz,jsonb)'::regprocedure,
    'public.apply_payment_refund(text,text,text,bigint,text,jsonb)'::regprocedure
  ] loop
    select pg_get_functiondef(v_proc) into v_definition;
    if position('assert_internal_or_business_member' in v_definition) = 0 then
      raise exception 'authorization helper missing from %', v_proc;
    end if;
    if has_function_privilege('anon', v_proc, 'EXECUTE')
       or has_function_privilege('authenticated', v_proc, 'EXECUTE') then
      raise exception 'browser role can execute privileged writer %', v_proc;
    end if;
    if not has_function_privilege('service_role', v_proc, 'EXECUTE') then
      raise exception 'service_role cannot execute privileged writer %', v_proc;
    end if;
  end loop;

  -- No claims at all is the genuine internal database path.
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.role', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform public.assert_internal_or_business_member(v_business);

  -- Explicit service_role JWT without a subject is also an internal path.
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  perform public.assert_internal_or_business_member(v_business);

  -- A JWT is never classified as internal merely because sub is absent.
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  begin
    perform public.assert_internal_or_business_member(v_business);
    raise exception 'anon JWT without sub was accepted';
  exception when sqlstate '42501' then null;
  end;

  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  begin
    perform public.assert_internal_or_business_member(v_business);
    raise exception 'authenticated JWT without sub was accepted';
  exception when sqlstate '42501' then null;
  end;

  -- Malformed claims and malformed subjects fail with the deliberate auth code.
  perform set_config('request.jwt.claims', '{"role":', true);
  begin
    perform public.assert_internal_or_business_member(v_business);
    raise exception 'malformed JWT JSON was accepted';
  exception when sqlstate '42501' then null;
  end;

  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"not-a-uuid"}', true);
  begin
    perform public.assert_internal_or_business_member(v_business);
    raise exception 'malformed subject UUID was accepted';
  exception when sqlstate '42501' then null;
  end;

  -- Unrecognized role plus a subject is not an internal/service context.
  perform set_config('request.jwt.claims',
    jsonb_build_object('role','unknown_role','sub',v_member)::text, true);
  begin
    perform public.assert_internal_or_business_member(v_business);
    raise exception 'unrecognized JWT role was accepted';
  exception when sqlstate '42501' then null;
  end;

  -- A non-member subject is denied under both authenticated and service_role.
  perform set_config('request.jwt.claims',
    jsonb_build_object('role','authenticated','sub',v_nonmember)::text, true);
  begin
    perform public.assert_internal_or_business_member(v_business);
    raise exception 'authenticated non-member was accepted';
  exception when sqlstate '42501' then null;
  end;

  perform set_config('request.jwt.claims',
    jsonb_build_object('role','service_role','sub',v_nonmember)::text, true);
  begin
    perform public.assert_internal_or_business_member(v_business);
    raise exception 'service_role token with non-member subject was accepted';
  exception when sqlstate '42501' then null;
  end;

  -- An inactive member is not a valid tenant member.
  perform set_config('request.jwt.claims',
    jsonb_build_object('role','authenticated','sub','7d000000-0000-4000-8000-000000000003')::text, true);
  begin
    perform public.assert_internal_or_business_member(v_business);
    raise exception 'inactive member was accepted';
  exception when sqlstate '42501' then null;
  end;

  -- A valid member subject is accepted regardless of whether the JWT role is
  -- authenticated or service_role: any non-null subject must prove membership.
  perform set_config('request.jwt.claims',
    jsonb_build_object('role','authenticated','sub',v_member)::text, true);
  perform public.assert_internal_or_business_member(v_business);

  perform set_config('request.jwt.claims',
    jsonb_build_object('role','service_role','sub',v_member)::text, true);
  perform public.assert_internal_or_business_member(v_business);

  -- Exercise the actual internal graph writer with no JWT at all.
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.role', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select count(*) into v_before from public.entity_relationships
   where business_id = v_business;
  perform public.link_entities(
    v_business, 'customer', '7e000000-0000-4000-8000-000000000011',
    'auth_probe_internal', 'deal', '7e000000-0000-4000-8000-000000000012');
  select count(*) into v_after from public.entity_relationships
   where business_id = v_business;
  if v_after <> v_before + 1 then
    raise exception 'no-JWT internal graph write did not persist';
  end if;

  -- The trusted service-role JWT without a subject is also an internal path.
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  select count(*) into v_before from public.entity_relationships
   where business_id = v_business;
  perform public.link_entities(
    v_business, 'customer', '7e000000-0000-4000-8000-000000000021',
    'auth_probe_service', 'deal', '7e000000-0000-4000-8000-000000000022');
  select count(*) into v_after from public.entity_relationships
   where business_id = v_business;
  if v_after <> v_before + 1 then
    raise exception 'service_role no-sub graph write did not persist';
  end if;

  -- Prove a denied browser-style JWT cannot persist a graph edge or conversion
  -- claim even when the function is invoked by the trusted service_role DB role.
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  select count(*) into v_before from public.entity_relationships
   where business_id = v_business;
  begin
    perform public.link_entities(
      v_business, 'customer', '7e000000-0000-4000-8000-000000000001',
      'auth_probe', 'deal', '7e000000-0000-4000-8000-000000000002');
    raise exception 'anon JWT persisted a graph edge';
  exception when sqlstate '42501' then null;
  end;
  select count(*) into v_after from public.entity_relationships
   where business_id = v_business;
  if v_after <> v_before then
    raise exception 'denied graph call persisted a relationship edge';
  end if;

  select count(*) into v_before from public.conversion_claims
   where provider = 'paystack' and reference = 'rpc-auth-denied-probe';
  begin
    perform public.claim_purchase_conversion(
      v_business, 'paystack', 'rpc-auth-denied-probe', 'starter', 1000, 'NGN', 'test');
    raise exception 'anon JWT persisted a conversion claim';
  exception when sqlstate '42501' then null;
  end;
  select count(*) into v_after from public.conversion_claims
   where provider = 'paystack' and reference = 'rpc-auth-denied-probe';
  if v_after <> v_before then
    raise exception 'denied conversion call persisted a claim';
  end if;

  -- The same claims guard must stop settlement before the pending ledger row
  -- changes to success.
  begin
    perform public.settle_payment('paystack', 'rpc-auth-settle-denied', now(), '{}'::jsonb);
    raise exception 'anon JWT settled a payment';
  exception when sqlstate '42501' then null;
  end;
  if (select status from public.payment_transactions
       where provider = 'paystack' and provider_reference = 'rpc-auth-settle-denied') <> 'pending' then
    raise exception 'denied settlement changed the payment ledger';
  end if;

  -- Refund authorization must run before a refund event is inserted or access
  -- is changed, even when the underlying payment is already successful.
  begin
    perform public.apply_payment_refund(
      'paystack', 'rpc-auth-refund-denied', 'rpc-auth-refund-denied-1',
      10000, 'refund.processed', '{}'::jsonb);
    raise exception 'anon JWT applied a refund';
  exception when sqlstate '42501' then null;
  end;
  if exists (select 1 from public.payment_refund_events
              where provider = 'paystack' and refund_id = 'rpc-auth-refund-denied-1') then
    raise exception 'denied refund inserted a refund event';
  end if;
  if (select status from public.payment_transactions
       where provider = 'paystack' and provider_reference = 'rpc-auth-refund-denied') <> 'success' then
    raise exception 'denied refund changed the payment ledger';
  end if;
end
$matrix$;

reset role;
rollback;

\echo 'PASS: privileged RPC claims matrix and browser ACL checks'
