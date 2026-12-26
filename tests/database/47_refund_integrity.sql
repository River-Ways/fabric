-- ============================================
-- Ads Gate F-03 — refund and reversal integrity (database half)
-- ============================================
-- STATUS: WIRED AND EXECUTED by the clean migration CI job.
-- The refund migrations are part of supabase/migrations/ and this suite runs
-- only after the complete chain has applied. Production ledger application is
-- verified separately; this test is not evidence of a production DB change.
--
-- Negative controls:
--   * Drop the `unique (provider, refund_id)` constraint and GROUP 2 fails:
--     a duplicate delivery applies a second refund.
--   * Make every refund revoke access and GROUP 3 fails: a partial refund
--     cancels a customer who kept the purchase.
--   * Rewrite the payment as `failed` instead of `refunded` and GROUP 1 fails
--     on the preserved history assertions.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/47_refund_integrity.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.assert_eq(p_actual anyelement, p_expected anyelement, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_actual IS DISTINCT FROM p_expected THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, p_actual;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_call_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok (denied): %', p_description;
    RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
DECLARE
  v_org    uuid := gen_random_uuid();
  v_org2   uuid := gen_random_uuid();
  v_tag    text := substr(replace(gen_random_uuid()::text, '-', ''), 1, 8);
  -- One business per scenario. A single shared business made GROUP 1's refund
  -- cancel the subscription GROUP 3 asserts is still active: the suite would
  -- have passed or failed on execution order rather than on behaviour.
  v_full   uuid := gen_random_uuid();
  v_part   uuid := gen_random_uuid();
  v_rev    uuid := gen_random_uuid();
  v_pre    uuid := gen_random_uuid();
  v_other  uuid := gen_random_uuid();
  v_owner  uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Org Refund ' || v_tag), (v_org2, 'Org Refund B ' || v_tag);
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_full,  'Refund Full '  || v_tag, v_org),
    (v_part,  'Refund Part '  || v_tag, v_org),
    (v_rev,   'Refund Rev '   || v_tag, v_org),
    (v_pre,   'Refund Pre '   || v_tag, v_org),
    (v_other, 'Refund Other ' || v_tag, v_org2);

  INSERT INTO auth.users (id, email) VALUES (v_owner, 'refund-' || v_tag || '@fixture.test');
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active)
    VALUES (gen_random_uuid(), v_full, v_owner, 'Refund Owner', 'refund-' || v_tag || '@fixture.test', 'owner', 'owner', true, true);

  INSERT INTO public.payment_transactions
    (business_id, provider, provider_reference, kind, plan_code, billing_cycle, amount_cents, currency, status, verified_at, paid_at, metadata)
  VALUES
    (v_full,  'paystack', 'rf_full_'  || v_tag, 'subscription_checkout', 'starter', 'monthly', 1612500,  'NGN', 'success', now(), now(), '{}'::jsonb),
    (v_part,  'paystack', 'rf_part_'  || v_tag, 'subscription_checkout', 'team',    'monthly', 4800000,  'NGN', 'success', now(), now(), '{}'::jsonb),
    (v_rev,   'paystack', 'rf_rev_'   || v_tag, 'subscription_checkout', 'pro',     'monthly', 18600000, 'NGN', 'success', now(), now(), '{}'::jsonb),
    (v_pre,   'paystack', 'rf_pre_'   || v_tag, 'subscription_checkout', 'starter', 'monthly', 1612500,  'NGN', 'pending', null, null, '{}'::jsonb),
    (v_other, 'paystack', 'rf_other_' || v_tag, 'subscription_checkout', 'scale',   'monthly', 38000000, 'NGN', 'success', now(), now(), '{}'::jsonb);

  INSERT INTO public.business_subscriptions (business_id, provider, plan_code, plan_name, status, billing_cycle, amount_cents, currency)
  VALUES
    (v_full,  'paystack', 'starter', 'Starter', 'active', 'monthly', 1612500,  'NGN'),
    (v_part,  'paystack', 'team',    'Team',    'active', 'monthly', 4800000,  'NGN'),
    (v_rev,   'paystack', 'pro',     'Pro',     'active', 'monthly', 18600000, 'NGN'),
    (v_other, 'paystack', 'scale',   'Scale',   'active', 'monthly', 38000000, 'NGN');

  PERFORM set_config('test.full',  v_full::text,  true);
  PERFORM set_config('test.part',  v_part::text,  true);
  PERFORM set_config('test.rev',   v_rev::text,   true);
  PERFORM set_config('test.pre',   v_pre::text,   true);
  PERFORM set_config('test.other', v_other::text, true);
  PERFORM set_config('test.owner', v_owner::text, true);
  PERFORM set_config('test.tag',   v_tag, true);
END $fixture$;

-- ---------------------------------------------------------------------------
-- GROUP 1: a full refund revokes access and preserves the payment history
-- ---------------------------------------------------------------------------
DO $g1$
DECLARE
  v_ref text := 'rf_full_' || current_setting('test.tag');
  r jsonb;
BEGIN
  r := public.apply_payment_refund('paystack', v_ref, 'refund_full_1', 1612500, 'refund.processed', '{}'::jsonb);

  PERFORM tests.assert_eq((r ->> 'applied')::boolean, true, 'the refund applies');
  PERFORM tests.assert_eq(r ->> 'refund_scope', 'full', 'a refund covering the full amount is scoped full');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions WHERE provider_reference = v_ref),
    'refunded', 'the ledger moves to refunded');

  -- History is preserved: the payment is not rewritten as failed.
  PERFORM tests.assert_eq(
    (SELECT (amount_cents, verified_at IS NOT NULL, paid_at IS NOT NULL)
       FROM public.payment_transactions WHERE provider_reference = v_ref),
    (1612500::int, true, true), 'amount, verified_at and paid_at survive the refund');

  PERFORM tests.assert_eq(
    (SELECT status FROM public.business_subscriptions WHERE business_id = current_setting('test.full')::uuid),
    'cancelled', 'the subscription is cancelled');

  PERFORM tests.assert_eq(
    (SELECT plan FROM public.business_entitlements WHERE business_id = current_setting('test.full')::uuid),
    'free', 'the entitlement is downgraded to free by the sync trigger');
END $g1$;

-- ---------------------------------------------------------------------------
-- GROUP 2: a duplicate delivery applies nothing
-- ---------------------------------------------------------------------------
DO $g2$
DECLARE
  v_ref text := 'rf_full_' || current_setting('test.tag');
  r jsonb;
BEGIN
  r := public.apply_payment_refund('paystack', v_ref, 'refund_full_1', 1612500, 'refund.processed', '{}'::jsonb);
  PERFORM tests.assert_eq((r ->> 'already_applied')::boolean, true, 'the duplicate is recognised');
  PERFORM tests.assert_eq(
    (SELECT count(*)::int FROM public.payment_refund_events WHERE refund_id = 'refund_full_1'),
    1, 'exactly one refund row exists');
END $g2$;

-- ---------------------------------------------------------------------------
-- GROUP 3: a partial refund leaves access alone; completing it revokes
-- ---------------------------------------------------------------------------
DO $g3$
DECLARE
  v_ref text := 'rf_part_' || current_setting('test.tag');
  r jsonb;
BEGIN
  r := public.apply_payment_refund('paystack', v_ref, 'refund_part_1', 1000000, 'refund.processed', '{}'::jsonb);
  PERFORM tests.assert_eq(r ->> 'refund_scope', 'partial', 'a refund below the amount is partial');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.business_subscriptions WHERE business_id = current_setting('test.part')::uuid),
    'active', 'a partial refund does not cancel the subscription');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions WHERE provider_reference = v_ref),
    'success', 'a partial refund leaves the payment settled');

  -- The remainder arrives: cumulative now covers the payment.
  r := public.apply_payment_refund('paystack', v_ref, 'refund_part_2', 3800000, 'refund.processed', '{}'::jsonb);
  PERFORM tests.assert_eq(r ->> 'refund_scope', 'full', 'the completing refund is scoped full');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions WHERE provider_reference = v_ref),
    'refunded', 'the completing refund moves the ledger to refunded');
END $g3$;

-- ---------------------------------------------------------------------------
-- GROUP 4: a reversal (dispute) revokes
-- ---------------------------------------------------------------------------
DO $g4$
DECLARE
  v_ref text := 'rf_rev_' || current_setting('test.tag');
  r jsonb;
BEGIN
  r := public.apply_payment_refund('paystack', v_ref, 'dispute_1', 18600000, 'charge.dispute.create', '{}'::jsonb);
  PERFORM tests.assert_eq(r ->> 'refund_scope', 'reversal', 'a dispute is a reversal');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions WHERE provider_reference = v_ref),
    'refunded', 'the disputed payment is marked refunded');
END $g4$;

-- ---------------------------------------------------------------------------
-- GROUP 5: a refund before settlement changes nothing
-- ---------------------------------------------------------------------------
DO $g5$
DECLARE
  v_ref text := 'rf_pre_' || current_setting('test.tag');
  r jsonb;
BEGIN
  r := public.apply_payment_refund('paystack', v_ref, 'refund_pre_1', 1612500, 'refund.processed', '{}'::jsonb);
  PERFORM tests.assert_eq(r ->> 'reason', 'not_settled', 'the pre-settlement refund is deferred');
  PERFORM tests.assert_eq((r ->> 'applied')::boolean, false, 'it reports that nothing was applied');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions WHERE provider_reference = v_ref),
    'pending', 'the pending payment is untouched — pending -> refunded is not a legal transition');

  -- The provider refund can arrive before the charge-success webhook. When the
  -- same ledger later settles, the database trigger must reconcile the original
  -- refund id; a duplicate webhook is not required to restore correct access.
  r := public.settle_payment('paystack', v_ref, now(), '{}'::jsonb);
  PERFORM tests.assert_eq(
    r ->> 'subscription_status',
    'cancelled', 'settlement reports the post-refund subscription state');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions WHERE provider_reference = v_ref),
    'refunded', 'settlement immediately reconciles the earlier full refund');
  PERFORM tests.assert_eq(
    (SELECT scope FROM public.payment_refund_events WHERE refund_id = 'refund_pre_1'),
    'full', 'the pre-settlement refund row is promoted to full');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.business_subscriptions WHERE business_id = current_setting('test.pre')::uuid),
    'cancelled', 'the subscription created by settlement is cancelled by the deferred refund');
  PERFORM tests.assert_eq(
    (SELECT plan FROM public.business_entitlements WHERE business_id = current_setting('test.pre')::uuid),
    'free', 'the entitlement remains free after refund-before-settlement reconciliation');

  -- A provider retry after reconciliation must remain a no-op; the original
  -- refund event must not be promoted or applied a second time.
  r := public.apply_payment_refund('paystack', v_ref, 'refund_pre_1', 1612500, 'refund.processed', '{}'::jsonb);
  PERFORM tests.assert_eq((r ->> 'already_applied')::boolean, true,
    'a post-settlement duplicate of the pre-settlement refund is idempotent');
  PERFORM tests.assert_eq(
    (SELECT count(*)::int FROM public.payment_refund_events WHERE refund_id = 'refund_pre_1'),
    1, 'the pre-settlement refund remains one event after duplicate delivery');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions WHERE provider_reference = v_ref),
    'refunded', 'a duplicate cannot change the refunded ledger state');

  -- A genuinely new successful payment must still be able to reactivate the
  -- business. The guard is tied to the refunded reference, not a permanent
  -- business-level cancellation flag.
  INSERT INTO public.payment_transactions
    (business_id, provider, provider_reference, kind, plan_code, billing_cycle,
     amount_cents, currency, status, metadata)
  VALUES
    (current_setting('test.pre')::uuid, 'paystack',
     'rf_pre_retry_' || current_setting('test.tag'),
     'subscription_checkout', 'starter', 'monthly', 1612500, 'NGN', 'pending', '{}'::jsonb);

  r := public.settle_payment(
    'paystack', 'rf_pre_retry_' || current_setting('test.tag'), now(), '{}'::jsonb);
  PERFORM tests.assert_eq(r ->> 'subscription_status', 'active',
    'a new successful payment can reactivate after an earlier refunded payment');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.business_subscriptions
      WHERE business_id = current_setting('test.pre')::uuid),
    'active', 'the new payment reference restores an active subscription');
  PERFORM tests.assert_eq(
    (SELECT plan FROM public.business_entitlements
      WHERE business_id = current_setting('test.pre')::uuid),
    'starter', 'the new successful payment restores its paid entitlement');
END $g5$;

-- ---------------------------------------------------------------------------
-- GROUP 6: unknown reference and tenant isolation
-- ---------------------------------------------------------------------------
DO $g6$
DECLARE
  r jsonb;
BEGIN
  r := public.apply_payment_refund('paystack', 'does_not_exist_' || current_setting('test.tag'),
                                   'refund_unknown_1', 100, 'refund.processed', '{}'::jsonb);
  PERFORM tests.assert_eq(r ->> 'reason', 'unknown_reference', 'an unknown reference is refused');

  PERFORM tests.assert_eq(
    (SELECT status FROM public.business_subscriptions WHERE business_id = current_setting('test.other')::uuid),
    'active', 'another tenant''s subscription is untouched by our refund');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions WHERE provider_reference = 'rf_other_' || current_setting('test.tag')),
    'success', 'another tenant''s payment is untouched');
END $g6$;

-- ---------------------------------------------------------------------------
-- GROUP 7: no browser session can refund
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user(current_setting('test.owner')::uuid);

SELECT tests.assert_call_denied(
  $sql$SELECT public.apply_payment_refund('paystack', 'anything', 'x', 1, 'refund.processed', '{}'::jsonb)$sql$,
  'an authenticated session cannot apply a refund');

RESET ROLE;

DO $done$
BEGIN
  RAISE NOTICE 'ALL REFUND INTEGRITY CHECKS PASSED';
END $done$;

ROLLBACK;
