-- ============================================
-- Ads Gate F-04 — atomic settlement (database half)
-- ============================================
-- STATUS: NOT RUN. The migration it tests is deliberately unapplied
-- (supabase/migrations_pending/), so this suite has never executed.
--
-- WIRING IS PART OF PROMOTION. When the migration is promoted, add
-- `46_settlement_atomicity` to the `db_specs` array in
-- scripts/verify-local-ci.sh. Left unwired on purpose: a self-skipping suite
-- that prints PASS without the function would be indistinguishable from a real
-- pass (F-05, dormant gate).
--
-- Negative controls (each is a real revert of the fix):
--   * Replace the body with the pre-F-04 two-step shape (update the ledger in
--     the caller, upsert the subscription in a second statement) and GROUP 3
--     fails: the ledger stays `success` after the subscription write raises.
--   * Drop `for update` and run two connections; GROUP 4 becomes flaky or
--     double-settles.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/46_settlement_atomicity.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_eq(p_actual anyelement, p_expected anyelement, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_actual IS DISTINCT FROM p_expected THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, p_actual;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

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

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- ---------------------------------------------------------------- fixtures
DO $fixture$
DECLARE
  v_org    uuid := gen_random_uuid();
  v_org2   uuid := gen_random_uuid();
  v_biz    uuid := gen_random_uuid();
  v_biz2   uuid := gen_random_uuid();
  v_owner  uuid := gen_random_uuid();
  v_ref    text := 'settle_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ref2   text := v_ref || '_invoice';
  v_ref3   text := v_ref || '_broken';
  v_ref4   text := v_ref || '_repair';
BEGIN
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Org Settle'), (v_org2, 'Org Settle 2');
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz, 'Business Settle', v_org),
    (v_biz2, 'Business Settle 2', v_org2);
  INSERT INTO auth.users (id, email) VALUES (v_owner, 'settle-' || v_ref || '@fixture.test');
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active)
    VALUES (gen_random_uuid(), v_biz, v_owner, 'Settle Owner', 'settle-' || v_ref || '@fixture.test', 'owner', 'owner', true, true);

  INSERT INTO public.payment_transactions
    (business_id, provider, provider_reference, kind, plan_code, billing_cycle, amount_cents, currency, status, metadata)
  VALUES
    (v_biz, 'paystack', v_ref,    'subscription_checkout', 'starter', 'monthly', 1612500, 'NGN', 'pending', '{}'::jsonb),
    (v_biz, 'paystack', v_ref2,   'invoice',                null,      null,      500000, 'NGN', 'pending', '{}'::jsonb),
    (v_biz, 'paystack', v_ref3,   'subscription_checkout', 'team',    'monthly', 4800000, 'NGN', 'pending', '{}'::jsonb),
    -- a settled row that never got its subscription: the historical partial state
    (v_biz2, 'paystack', v_ref4,  'subscription_checkout', 'pro',     'yearly', 186000000, 'NGN', 'success',
       jsonb_build_object('paid_at_settled', true));

  PERFORM set_config('test.biz', v_biz::text, true);
  PERFORM set_config('test.biz2', v_biz2::text, true);
  PERFORM set_config('test.ref', v_ref, true);
  PERFORM set_config('test.ref2', v_ref2, true);
  PERFORM set_config('test.ref3', v_ref3, true);
  PERFORM set_config('test.ref4', v_ref4, true);
  PERFORM set_config('test.owner', v_owner::text, true);
END $fixture$;

-- ---------------------------------------------------------------------------
-- GROUP 1: one call produces ledger + subscription + entitlement together
-- ---------------------------------------------------------------------------
DO $g1$
DECLARE
  r jsonb;
BEGIN
  r := public.settle_payment('paystack', current_setting('test.ref'),
                             '2026-12-25T10:00:00Z'::timestamptz, '{}'::jsonb);

  PERFORM tests.assert_eq((r ->> 'settled')::boolean, true, 'the payment settles');
  PERFORM tests.assert_eq(r ->> 'subscription_status', 'active', 'the subscription is active in the same call');
  PERFORM tests.assert_eq(r ->> 'entitlement_plan', 'starter', 'the entitlement was written by the sync trigger');

  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions
      WHERE provider = 'paystack' AND provider_reference = current_setting('test.ref')),
    'success', 'the ledger is success');

  PERFORM tests.assert_eq(
    (SELECT count(*)::int FROM public.subscription_payments
      WHERE provider = 'paystack' AND provider_payment_id = current_setting('test.ref')),
    1, 'exactly one subscription payment was recorded');
END $g1$;

-- ---------------------------------------------------------------------------
-- GROUP 2: idempotent replay adds nothing
-- ---------------------------------------------------------------------------
DO $g2$
DECLARE
  r jsonb;
BEGIN
  r := public.settle_payment('paystack', current_setting('test.ref'),
                             '2026-12-25T10:00:00Z'::timestamptz, '{}'::jsonb);

  PERFORM tests.assert_eq((r ->> 'already_settled')::boolean, true, 'a replay reports already_settled');
  PERFORM tests.assert_eq(
    (SELECT count(*)::int FROM public.subscription_payments
      WHERE provider = 'paystack' AND provider_payment_id = current_setting('test.ref')),
    1, 'the replay did not duplicate the subscription payment');
END $g2$;

-- ---------------------------------------------------------------------------
-- GROUP 3: a failure inside the transaction rolls the ledger back
-- ---------------------------------------------------------------------------
-- A BEFORE INSERT trigger on business_subscriptions raises for one business.
-- Before F-04 this left the ledger at `success` with no subscription; now the
-- whole transaction aborts, so the ledger is still `pending` and retryable.
DO $g3$
DECLARE
  v_ref text := current_setting('test.ref3');
BEGIN
  CREATE OR REPLACE FUNCTION tests.fail_subscription_write() RETURNS trigger AS $trg$
  BEGIN
    RAISE EXCEPTION 'injected subscription failure';
  END $trg$ LANGUAGE plpgsql;

  CREATE TRIGGER trg_fail_subscription_write
    BEFORE INSERT OR UPDATE ON public.business_subscriptions
    FOR EACH ROW EXECUTE FUNCTION tests.fail_subscription_write();

  BEGIN
    PERFORM public.settle_payment('paystack', v_ref, now(), '{}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: settlement should have raised';
  EXCEPTION
    WHEN others THEN
      IF SQLERRM NOT LIKE '%injected subscription failure%' THEN
        RAISE;
      END IF;
  END;

  DROP TRIGGER trg_fail_subscription_write ON public.business_subscriptions;

  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions
      WHERE provider = 'paystack' AND provider_reference = v_ref),
    'pending', 'the ledger rolled back to pending — no settled payment without access');
END $g3$;

-- ---------------------------------------------------------------------------
-- GROUP 4: the retry after that failure succeeds normally
-- ---------------------------------------------------------------------------
DO $g4$
DECLARE
  r jsonb;
BEGIN
  r := public.settle_payment('paystack', current_setting('test.ref3'), now(), '{}'::jsonb);
  PERFORM tests.assert_eq((r ->> 'settled')::boolean, true, 'the retry settles once the blocker is gone');
  PERFORM tests.assert_eq(
    (SELECT sb.status FROM public.business_subscriptions sb
       JOIN public.payment_transactions pt ON pt.business_id = sb.business_id
      WHERE pt.provider_reference = current_setting('test.ref3')),
    'active', 'the retry activates the subscription');
END $g4$;

-- ---------------------------------------------------------------------------
-- GROUP 5: a non-subscription settlement defers to the invoice path
-- ---------------------------------------------------------------------------
DO $g5$
DECLARE
  r jsonb;
BEGIN
  r := public.settle_payment('paystack', current_setting('test.ref2'), now(), '{}'::jsonb);
  PERFORM tests.assert_eq(r ->> 'reason', 'not_subscription', 'an invoice settlement is deferred to the caller');
  PERFORM tests.assert_eq((r ->> 'settled')::boolean, true, 'the ledger is still settled atomically');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.payment_transactions
      WHERE provider = 'paystack' AND provider_reference = current_setting('test.ref2')),
    'success', 'the invoice payment ledger row is success');
END $g5$;

-- ---------------------------------------------------------------------------
-- GROUP 6: a settled row missing its subscription is repaired
-- ---------------------------------------------------------------------------
DO $g6$
DECLARE
  r jsonb;
BEGIN
  r := public.settle_payment('paystack', current_setting('test.ref4'), now(), '{}'::jsonb);
  PERFORM tests.assert_eq((r ->> 'already_settled')::boolean, true, 'the already-settled row is recognised');
  PERFORM tests.assert_eq((r ->> 'repaired')::boolean, true, 'the missing subscription is repaired');
  PERFORM tests.assert_eq(
    (SELECT status FROM public.business_subscriptions WHERE business_id = current_setting('test.biz2')::uuid),
    'active', 'the repaired subscription is active');
  PERFORM tests.assert_eq(
    (SELECT plan FROM public.business_entitlements WHERE business_id = current_setting('test.biz2')::uuid),
    'pro', 'the repaired entitlement matches the paid plan');
END $g6$;

-- ---------------------------------------------------------------------------
-- GROUP 7: no browser session can settle a payment
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user(current_setting('test.owner')::uuid);

SELECT tests.assert_call_denied(
  $sql$SELECT public.settle_payment('paystack', 'anything', now(), '{}'::jsonb)$sql$,
  'an authenticated session cannot settle a payment');

RESET ROLE;

DO $done$
BEGIN
  RAISE NOTICE 'ALL SETTLEMENT ATOMICITY CHECKS PASSED';
END $done$;

ROLLBACK;
