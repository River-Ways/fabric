-- ============================================================================
-- Ads Gate F-04 — atomic settlement
--
-- STATUS: INCLUDED IN THE CANONICAL MIGRATION CHAIN.
-- The migration has passed a clean PostgreSQL chain replay in CI, including
-- its settlement atomicity regression suite. This does not assert that the
-- migration is present in the production Supabase ledger; production
-- application must be verified separately before release certification.
--
-- THE DEFECT
--   `paystack-verify` and `paystack-webhook` each moved the ledger to `success`
--   in one PostgREST call, then upserted `business_subscriptions` in a SECOND
--   transaction. The claim committed first, so a failure in between left:
--
--       payment_transactions.status = 'success'
--       business_subscriptions      = unchanged
--       business_entitlements       = unchanged
--
--   The customer had paid and had no access. It was also unrecoverable from the
--   browser-return path, because the claim was already spent: the retry found
--   status='success', skipped the settlement block entirely, and reported
--   success again. Only a re-delivered webhook could repair it, and only if it
--   arrived.
--
-- THE FIX
--   One database function, one transaction. The ledger transition, the
--   subscription write and (through the existing AFTER trigger) the entitlement
--   write either all commit or all roll back. A failure leaves the ledger
--   `pending`, which is retryable by construction.
--
-- CONCURRENCY
--   `select ... for update` on the ledger row serialises a racing webhook and
--   browser return. The second caller blocks until the first commits, then sees
--   status='success' and returns `already_settled`. No advisory locks, no
--   application-level check.
--
-- TENANT ISOLATION
--   The function takes no business_id. It derives the business from the ledger
--   row keyed by (provider, reference), so a caller cannot target a business it
--   is not settling. Membership is re-resolved by the edge function before this
--   is called.
--
-- SCOPE, HONESTLY
--   Subscription and entitlement settlement only. Invoice and accounting
--   settlement (`invoices`, `payments`) still run as separate statements in the
--   caller — recorded as F-04b and NOT fixed here.
-- ============================================================================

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
  if not v_is_subscription then
    -- Non-subscription payments have no subscription row to reconcile. Their
    -- ledger transition remains atomic here; invoice/accounting writes remain
    -- the caller's job (F-04b).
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

  -- Create/activate the subscription before moving the ledger to success.
  -- This ordering is required for a provider refund received before settlement:
  -- the ledger's AFTER UPDATE reconciliation trigger replays that refund. If
  -- the ledger were updated first, the refund trigger would find no active
  -- subscription to cancel, and this subsequent upsert would incorrectly grant
  -- paid access after the refund had already been applied.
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

    -- A pre-settlement refund may have been replayed by the ledger's AFTER
    -- trigger and cancelled the subscription just inserted above. Refresh the
    -- row so the RPC response reports the committed state, not the pre-trigger
    -- active record returned by the INSERT.
    select * into v_sub
      from public.business_subscriptions
     where business_id = v_ledger.business_id;
  end if;

  -- The AFTER trigger sync_entitlement_from_subscription fires inside this
  -- same transaction, so the entitlement commits with the ledger and the
  -- subscription. That is the whole point of the function.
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

comment on function public.settle_payment(text, text, timestamptz, jsonb) is
  'Ads Gate F-04: settle a verified payment in ONE transaction — ledger to success, '
  'subscription upsert, and the entitlement write via the existing sync trigger. '
  'Locks the ledger row, so a racing webhook and browser return cannot double-settle. '
  'Returns settled / already_settled / not_settleable / unknown_reference / '
  'not_subscription. service_role only.';

-- No browser may settle a payment.
do $grants$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.settle_payment(text, text, timestamptz, jsonb) to service_role';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.settle_payment(text, text, timestamptz, jsonb) from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.settle_payment(text, text, timestamptz, jsonb) from anon';
  end if;
end
$grants$;

revoke all on function public.settle_payment(text, text, timestamptz, jsonb) from public;
