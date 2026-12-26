-- Canonical final fail-closed caller authorization for internal tenant/payment writers.
-- This deliberately sorts AFTER the later link_entities_internal_caller_final migration,
-- which otherwise overwrites link_entities with the unsafe sub-only guard.

-- Final authorization contract for privileged tenant/payment writers.
-- No-JWT database execution and service_role JWTs without a subject are internal.
-- Every present JWT is parsed and classified; anon, malformed, unknown roles,
-- missing authenticated subjects, invalid UUIDs and non-members fail closed.

create or replace function public.assert_internal_or_business_member(p_business_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $auth$
declare
  v_claims_text text;
  v_claims jsonb;
  v_role text;
  v_sub text;
  v_legacy_role text;
  v_legacy_sub text;
  v_subject uuid;
begin
  v_claims_text := nullif(pg_catalog.current_setting('request.jwt.claims', true), '');

  -- Support PostgREST's legacy per-claim GUCs too. A role/sub GUC means a JWT
  -- context exists even if request.jwt.claims itself is absent.
  if v_claims_text is null then
    v_legacy_role := nullif(pg_catalog.current_setting('request.jwt.claim.role', true), '');
    v_legacy_sub := nullif(pg_catalog.current_setting('request.jwt.claim.sub', true), '');
    if v_legacy_role is null and v_legacy_sub is null then
      return; -- genuinely absent JWT: trusted database/trigger execution
    end if;
    v_claims := pg_catalog.jsonb_build_object('role', v_legacy_role, 'sub', v_legacy_sub);
  else
    begin
      v_claims := v_claims_text::jsonb;
    exception when others then
      raise exception 'NOT_AUTHORIZED' using errcode = '42501';
    end;
    if pg_catalog.jsonb_typeof(v_claims) <> 'object' then
      raise exception 'NOT_AUTHORIZED' using errcode = '42501';
    end if;
  end if;

  v_role := v_claims ->> 'role';
  v_sub := nullif(v_claims ->> 'sub', '');

  if v_role = 'anon' then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  -- Only the trusted service-role context without a user subject is an
  -- internal JWT caller. A service-role token carrying a subject is treated
  -- as that subject and must prove membership like every other user token.
  if v_role = 'service_role' and v_sub is null then
    return;
  end if;

  if v_role not in ('authenticated', 'service_role') or v_sub is null then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  begin
    v_subject := v_sub::uuid;
  exception when others then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end;

  -- Bind membership to the subject parsed from the claims, not to a
  -- caller-controlled business context or an implicit auth.uid() lookup.
  -- Both active flags must permit access; the schema keeps them synchronized,
  -- but the conjunction remains fail-closed if drift ever reappears.
  if p_business_id is null or not exists (
    select 1
      from public.staff s
     where s.user_id = v_subject
       and s.business_id = p_business_id
       and s.active is true
       and s.is_active is true
  ) then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
end;
$auth$;

revoke all on function public.assert_internal_or_business_member(uuid) from public;


create or replace function public.link_entities(
  p_business_id uuid,
  p_source_type text,
  p_source_id uuid,
  p_relationship text,
  p_target_type text,
  p_target_id uuid,
  p_origin text default 'derived',
  p_confidence numeric default null,
  p_metadata jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
  perform public.assert_internal_or_business_member(p_business_id);

  insert into public.entity_relationships (
    business_id, source_type, source_id,
    relationship, target_type, target_id,
    origin, confidence, metadata
  )
  values (
    p_business_id, p_source_type, p_source_id,
    p_relationship, p_target_type, p_target_id,
    p_origin, p_confidence, p_metadata
  )
  on conflict (business_id, source_type, source_id, relationship, target_type, target_id)
  do update set
    metadata = excluded.metadata,
    confidence = coalesce(excluded.confidence, entity_relationships.confidence);
end;
$fn$;

create or replace function public.claim_purchase_conversion(
  p_business_id uuid,
  p_provider    text,
  p_reference   text,
  p_plan_code   text,
  p_value_cents bigint,
  p_currency    text,
  p_claimed_by  text default 'edge'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_provider text := lower(coalesce(p_provider, ''));
  v_id       uuid;
  v_existing public.conversion_claims;
begin
  perform public.assert_internal_or_business_member(p_business_id);

  if p_business_id is null or coalesce(btrim(p_reference), '') = '' then
    raise exception 'business_id and reference are required' using errcode = '22023';
  end if;
  if p_value_cents is null or p_value_cents <= 0 then
    raise exception 'value_cents must be positive' using errcode = '22023';
  end if;
  if v_provider not in ('paystack', 'paddle') then
    raise exception 'unsupported provider: %', p_provider using errcode = '22023';
  end if;

  insert into public.conversion_claims
    (business_id, provider, reference, plan_code, value_cents, currency, claimed_by)
  values
    (p_business_id, v_provider, p_reference, p_plan_code, p_value_cents,
     upper(p_currency), coalesce(nullif(btrim(p_claimed_by), ''), 'edge'))
  on conflict (provider, reference) do nothing
  returning id into v_id;

  if v_id is not null then
    return jsonb_build_object(
      'claimed', true,
      'already_claimed', false,
      'id', v_id,
      'claimed_at', now()
    );
  end if;

  select * into v_existing
    from public.conversion_claims
   where provider = v_provider and reference = p_reference;

  return jsonb_build_object(
    'claimed', false,
    'already_claimed', true,
    'id', v_existing.id,
    'claimed_at', v_existing.claimed_at,
    'claimed_by', v_existing.claimed_by,
    'business_id', v_existing.business_id
  );
end;
$fn$;

create or replace function public.settle_payment(
  p_provider          text,
  p_reference         text,
  p_paid_at           timestamptz default null,
  p_provider_metadata jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_ledger      public.payment_transactions;
  v_paid_at     timestamptz := coalesce(p_paid_at, now());
  v_plan        text;
  v_cycle       text;
  v_base        bigint;
  v_next        timestamptz;
  v_sub         public.business_subscriptions;
  v_entitlement text;
  v_is_subscription boolean := false;
  v_settling    boolean := false;
  v_already     boolean := false;
begin
  if coalesce(btrim(p_reference), '') = '' then
    raise exception 'reference is required' using errcode = '22023';
  end if;

  -- Serialise every settlement of this reference. A webhook and a browser
  -- return arriving together take this lock in turn.
  select * into v_ledger
    from public.payment_transactions
   where provider = lower(p_provider)
     and provider_reference = p_reference
     for update;

  if not found then
    return jsonb_build_object('settled', false, 'reason', 'unknown_reference');
  end if;

  perform public.assert_internal_or_business_member(v_ledger.business_id);

  v_is_subscription := v_ledger.kind in ('subscription', 'subscription_checkout');

  if v_ledger.status = 'success' then
    v_already := true;
  elsif v_ledger.status in ('pending', 'processing') then
    v_settling := true;
  else
    return jsonb_build_object(
      'settled', false,
      'reason', 'not_settleable',
      'status', v_ledger.status,
      'business_id', v_ledger.business_id
    );
  end if;

  -- A settled row may still be missing its subscription: that is the historical
  -- partial state the pre-F-04 code could leave behind. Repairing it here keeps
  -- the old webhook's self-healing property, now inside one transaction.
  if v_already and v_is_subscription then
    select * into v_sub
      from public.business_subscriptions
     where business_id = v_ledger.business_id;

    if found
       and v_sub.status = 'active'
       and v_sub.plan_code = coalesce(nullif(v_ledger.plan_code, ''), 'starter') then
      select e.plan into v_entitlement
        from public.business_entitlements e
       where e.business_id = v_ledger.business_id;
      return jsonb_build_object(
        'settled', false,
        'already_settled', true,
        'business_id', v_ledger.business_id,
        'kind', v_ledger.kind,
        'status', v_ledger.status,
        'subscription_status', v_sub.status,
        'entitlement_plan', v_entitlement
      );
    end if;
  end if;

  -- ---- the single transaction's writes -----------------------------------
  -- Non-subscription payments have no subscription to reconcile. Their
  -- ledger transition can happen immediately. Subscription settlement is
  -- deferred until AFTER the subscription upsert so the status trigger can
  -- reconcile any provider refund received before settlement.
  if not v_is_subscription then
    if v_settling then
      update public.payment_transactions
         set status      = 'success',
             verified_at = now(),
             paid_at     = v_paid_at,
             metadata    = coalesce(v_ledger.metadata, '{}'::jsonb)
                           || coalesce(p_provider_metadata, '{}'::jsonb)
                           || jsonb_build_object('paystack_status', 'success'),
             updated_at  = now()
       where id = v_ledger.id;
    end if;
    -- Ledger settled; invoice/accounting writes remain the caller's job (F-04b).
    return jsonb_build_object(
      'settled', v_settling,
      'already_settled', v_already,
      'reason', 'not_subscription',
      'business_id', v_ledger.business_id,
      'kind', v_ledger.kind
    );
  end if;

  -- A repaired row is dated from the original payment, not from the repair.
  v_paid_at := coalesce(v_ledger.paid_at, v_paid_at);

  v_plan  := coalesce(nullif(v_ledger.plan_code, ''), 'starter');
  v_cycle := case when v_ledger.billing_cycle = 'yearly' then 'yearly' else 'monthly' end;

  -- Avenize's price excludes a customer-paid Paystack fee; the base amount is
  -- what the subscription records, matching the previous behaviour.
  begin
    v_base := (v_ledger.metadata ->> 'base_amount_cents')::numeric::bigint;
  exception
    when invalid_text_representation or numeric_value_out_of_range then
      v_base := null;
  end;
  if v_base is null or v_base <= 0 then
    v_base := v_ledger.amount_cents::bigint;
  end if;

  -- Calendar-correct period. The two callers previously disagreed here:
  -- verify used now()+30 days and the webhook used paid_at+1 month.
  v_next := case
              when v_cycle = 'yearly' then v_paid_at + interval '1 year'
              else v_paid_at + interval '1 month'
            end;

  insert into public.business_subscriptions (
    business_id, provider, plan_code, plan_name, status, billing_cycle,
    amount_cents, currency, start_date, next_billing_date,
    trial_ends_at, cancelled_at, cancel_at_period_end, last_payment_reference, updated_at
  )
  values (
    v_ledger.business_id, lower(p_provider), v_plan, initcap(v_plan), 'active', v_cycle,
    v_base, v_ledger.currency, v_paid_at, v_next,
    null, null, false, p_reference, now()
  )
  on conflict (business_id) do update set
    provider                = excluded.provider,
    plan_code               = excluded.plan_code,
    plan_name               = excluded.plan_name,
    status                  = 'active',
    billing_cycle           = excluded.billing_cycle,
    amount_cents            = excluded.amount_cents,
    currency                = excluded.currency,
    next_billing_date       = excluded.next_billing_date,
    trial_ends_at           = null,
    cancelled_at            = null,
    cancel_at_period_end    = false,
    last_payment_reference  = excluded.last_payment_reference,
    updated_at              = now()
  returning * into v_sub;

  -- Transition the ledger only after its subscription exists. The AFTER
  -- status trigger replays pre-settlement refunds inside this transaction.
  -- A full refund may change the ledger to refunded and cancel the subscription
  -- just created above, so re-read the subscription for an accurate response.
  if v_settling then
    update public.payment_transactions
       set status      = 'success',
           verified_at = now(),
           paid_at     = v_paid_at,
           metadata    = coalesce(v_ledger.metadata, '{}'::jsonb)
                         || coalesce(p_provider_metadata, '{}'::jsonb)
                         || jsonb_build_object('paystack_status', 'success'),
           updated_at  = now()
     where id = v_ledger.id;

    select * into v_sub
      from public.business_subscriptions
     where business_id = v_ledger.business_id;
  end if;

  -- The entitlement sync trigger and refund reconciliation both run inside
  -- this transaction; the response below reflects their final committed state.
  insert into public.subscription_payments (
    business_id, subscription_id, provider, provider_payment_id,
    amount_cents, currency, status, description, paid_at
  )
  select v_ledger.business_id, v_sub.id, lower(p_provider), p_reference,
         v_ledger.amount_cents, v_ledger.currency, 'successful',
         initcap(v_plan) || ' plan (' || v_cycle || ')', v_paid_at
   where not exists (
     select 1 from public.subscription_payments sp
      where sp.provider = lower(p_provider)
        and sp.provider_payment_id = p_reference
   );

  select e.plan into v_entitlement
    from public.business_entitlements e
   where e.business_id = v_ledger.business_id;

  return jsonb_build_object(
    'settled', v_settling,
    'already_settled', v_already,
    'repaired', v_already,
    'business_id', v_ledger.business_id,
    'kind', v_ledger.kind,
    'plan_code', v_plan,
    'billing_cycle', v_cycle,
    'subscription_status', v_sub.status,
    'entitlement_plan', v_entitlement
  );
end;
$fn$;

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

  perform public.assert_internal_or_business_member(v_ledger.business_id);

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


-- These writers are internal-only. Authenticated browser roles cannot execute
-- them even if a broad historical GRANT appears earlier in the migration chain.
do $acl$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) from anon';
    execute 'revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from anon';
    execute 'revoke all on function public.settle_payment(text, text, timestamptz, jsonb) from anon';
    execute 'revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from anon';
    execute 'revoke all on function public.assert_internal_or_business_member(uuid) from anon';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) from authenticated';
    execute 'revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from authenticated';
    execute 'revoke all on function public.settle_payment(text, text, timestamptz, jsonb) from authenticated';
    execute 'revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from authenticated';
    execute 'revoke all on function public.assert_internal_or_business_member(uuid) from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) to service_role';
    execute 'grant execute on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) to service_role';
    execute 'grant execute on function public.settle_payment(text, text, timestamptz, jsonb) to service_role';
    execute 'grant execute on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) to service_role';
    execute 'grant execute on function public.assert_internal_or_business_member(uuid) to service_role';
  end if;
end
$acl$;

revoke all on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) from public;
revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from public;
revoke all on function public.settle_payment(text, text, timestamptz, jsonb) from public;
revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from public;

do $assert_acl$
declare
  v_proc regprocedure;
begin
  foreach v_proc in array array[
    'public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)'::regprocedure,
    'public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text)'::regprocedure,
    'public.settle_payment(text, text, timestamptz, jsonb)'::regprocedure,
    'public.apply_payment_refund(text, text, text, bigint, text, jsonb)'::regprocedure
  ] loop
    if has_function_privilege('anon', v_proc, 'EXECUTE')
       or has_function_privilege('authenticated', v_proc, 'EXECUTE') then
      raise exception 'privileged writer remains browser-executable: %', v_proc;
    end if;
    if not has_function_privilege('service_role', v_proc, 'EXECUTE') then
      raise exception 'service_role lost required writer execution: %', v_proc;
    end if;
  end loop;
end
$assert_acl$;

