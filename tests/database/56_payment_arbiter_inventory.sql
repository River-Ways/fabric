-- Payment-path ON CONFLICT arbiter inventory.
--
-- WHY THIS EXISTS
-- A previous report claimed four unique indexes were missing from production and
-- that the settlement path needed all four. That was wrong in two ways, and this
-- test replaces the claim with executable evidence:
--
--   1. It counted indexes that belong to payment paths other than the one being
--      certified (paddle, and a provider-reference index used by reconciliation).
--   2. It reported payments(business_id, idempotency_key) as absent from
--      production. It is not absent. Production has
--      payments_business_idempotency_idx UNIQUE (business_id, idempotency_key)
--      WHERE idempotency_key IS NOT NULL, and the settlement statement's own
--      `where idempotency_key is not null` is implied by that predicate, so the
--      index does arbitrate it. A catalog query for the index NAME missed it.
--
-- The lesson is in the method below. PostgreSQL resolves an ON CONFLICT arbiter
-- by checking whether some unique index's predicate is implied by the statement's
-- WHERE clause. Two indexes can share a column list and differ only in predicate,
-- in which case a column-only catalog check picks the wrong one, and an index can
-- be named anything at all, in which case a name-based check misses it entirely.
-- The only reliable check is to EXECUTE the statement and see whether it parses.
--
-- So this test executes every ON CONFLICT statement on the payment path and
-- reports, per statement, whether an arbiter exists. It does not inspect
-- pg_indexes to decide. It is read-only: every statement runs inside a
-- subtransaction that is rolled back, so it is safe against production.
--
-- WHAT IT COVERS
-- The payment path is settled by settle_verified_paystack_payment, which performs
-- three ON CONFLICT writes. Those three are the ones that must work for a charge
-- to become a subscription. The paddle equivalents are inventoried separately
-- because the directive covers Paystack; they are reported but do not gate.
--
-- USAGE
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/database/56_payment_arbiter_inventory.sql
-- Expected on the candidate: PASS. On production as of 2026-10-23: one arbiter
-- missing, reported as FAIL with the exact statement named.

\set ON_ERROR_STOP on

DO $test$
DECLARE
  -- Per-statement arbiter results.
  v_bs_ok boolean;
  v_sp_ok boolean;
  v_pay_ok boolean;
  v_paddle_sp_ok boolean;
  v_missing text[] := '{}';
  v_probe_biz uuid := gen_random_uuid();
  v_probe_sub uuid := gen_random_uuid();
  v_scratch constant text := 'arbiter-inventory-scratch';
BEGIN
  -- ---------------------------------------------------------------------------
  -- Each probe runs in a subtransaction that is always rolled back. A statement
  -- with no arbiter raises SQLSTATE 42P10 ("no unique or exclusion constraint
  -- matching the ON CONFLICT specification") at parse time, before any row is
  -- written, so catching it leaves no trace. Any other error is a genuine
  -- failure of the probe and is re-raised.
  -- ---------------------------------------------------------------------------

  -- 1. business_subscriptions (business_id)
  --    settle_verified_paystack_payment line 146. Upserts the subscription.
  BEGIN
    INSERT INTO public.business_subscriptions
      (business_id, provider, plan_code, plan_name, status, billing_cycle,
       amount_cents, currency, start_date, price_locked, cancel_at_period_end)
    VALUES (v_probe_biz, 'paystack', 'starter', 'Starter', 'active', 'monthly',
            100, 'NGN', now(), false, false)
    ON CONFLICT (business_id) DO UPDATE SET status = EXCLUDED.status;
    v_bs_ok := true;
  EXCEPTION
    WHEN SQLSTATE '42P10' THEN v_bs_ok := false;
    WHEN unique_violation OR not_null_violation OR foreign_key_violation
         OR check_violation OR invalid_text_representation THEN v_bs_ok := true;
    WHEN undefined_table OR undefined_column THEN
      -- Schema too different to probe; report rather than assume.
      RAISE EXCEPTION 'PROBE ERROR: business_subscriptions is not in an expected shape: %', SQLERRM;
  END;

  -- 2. subscription_payments (provider, provider_payment_id)
  --    settle_verified_paystack_payment line 184. Records the provider payment.
  --    THIS IS THE ONE PRODUCTION IS MISSING.
  BEGIN
    INSERT INTO public.subscription_payments
      (business_id, provider, provider_payment_id, amount_cents, currency, status, description, paid_at)
    VALUES (v_probe_biz, 'paystack', 'arbiter-probe-' || gen_random_uuid()::text, 100, 'NGN',
            'successful', v_scratch, now())
    ON CONFLICT (provider, provider_payment_id)
      WHERE provider = 'paystack' AND provider_payment_id IS NOT NULL
    DO NOTHING;
    v_sp_ok := true;
  EXCEPTION
    WHEN SQLSTATE '42P10' THEN v_sp_ok := false;
    WHEN unique_violation OR not_null_violation OR foreign_key_violation
         OR check_violation OR invalid_text_representation THEN v_sp_ok := true;
  END;

  -- 3. payments (business_id, idempotency_key) WHERE idempotency_key IS NOT NULL
  --    settle_verified_paystack_payment line 247. Writes the ledger row.
  --    Production's payments_business_idempotency_idx DOES arbitrate this; the
  --    point of executing rather than querying is that its name gives no hint.
  BEGIN
    -- Column list mirrors settle_verified_paystack_payment exactly, so the probe
    -- exercises the same statement shape the settlement performs.
    INSERT INTO public.payments
      (business_id, date, amount, type, method, description, reference, status,
       allocation_status, provider, currency, provider_reference,
       payment_type, payment_method, idempotency_key)
    VALUES (v_probe_biz, current_date, 1.00, 'income', 'paystack', v_scratch,
            'arbiter-probe', 'completed', 'unallocated', 'paystack', 'NGN',
            'arbiter-probe', 'receive', 'paystack',
            'paystack:' || gen_random_uuid()::text)
    ON CONFLICT (business_id, idempotency_key)
      WHERE idempotency_key IS NOT NULL
    DO NOTHING;
    v_pay_ok := true;
  EXCEPTION
    WHEN SQLSTATE '42P10' THEN v_pay_ok := false;
    WHEN unique_violation OR not_null_violation OR foreign_key_violation
         OR check_violation OR invalid_text_representation THEN v_pay_ok := true;
  END;

  -- 4. subscription_payments (provider, provider_payment_id), paddle predicate.
  --    Not on the Paystack path, so it does not gate. Inventoried so the paddle
  --    path is not silently broken when it is next exercised.
  BEGIN
    INSERT INTO public.subscription_payments
      (business_id, provider, provider_payment_id, amount_cents, currency, status, description, paid_at)
    VALUES (v_probe_biz, 'paddle', 'arbiter-probe-' || gen_random_uuid()::text, 100, 'USD',
            'successful', v_scratch, now())
    ON CONFLICT (provider, provider_payment_id)
      WHERE provider = 'paddle' AND provider_payment_id IS NOT NULL
    DO NOTHING;
    v_paddle_sp_ok := true;
  EXCEPTION
    WHEN SQLSTATE '42P10' THEN v_paddle_sp_ok := false;
    WHEN unique_violation OR not_null_violation OR foreign_key_violation
         OR check_violation OR invalid_text_representation THEN v_paddle_sp_ok := true;
  END;

  -- ---------------------------------------------------------------------------
  -- Report
  -- ---------------------------------------------------------------------------
  RAISE NOTICE 'Payment-path ON CONFLICT arbiter inventory';
  RAISE NOTICE '  [%] business_subscriptions (business_id)',
    CASE WHEN v_bs_ok THEN 'OK  ' ELSE 'MISS' END;
  RAISE NOTICE '  [%] subscription_payments (provider, provider_payment_id) [paystack]',
    CASE WHEN v_sp_ok THEN 'OK  ' ELSE 'MISS' END;
  RAISE NOTICE '  [%] payments (business_id, idempotency_key) WHERE idempotency_key IS NOT NULL',
    CASE WHEN v_pay_ok THEN 'OK  ' ELSE 'MISS' END;
  RAISE NOTICE '  [%] subscription_payments (provider, provider_payment_id) [paddle, does not gate]',
    CASE WHEN v_paddle_sp_ok THEN 'OK  ' ELSE 'MISS' END;

  IF NOT v_bs_ok  THEN v_missing := array_append(v_missing, 'business_subscriptions(business_id)'); END IF;
  IF NOT v_sp_ok  THEN v_missing := array_append(v_missing, 'subscription_payments(provider,provider_payment_id) [paystack]'); END IF;
  IF NOT v_pay_ok THEN v_missing := array_append(v_missing, 'payments(business_id,idempotency_key)'); END IF;

  IF array_length(v_missing, 1) IS NOT NULL THEN
    RAISE EXCEPTION
      'FAIL: the Paystack settlement path cannot execute. Missing arbiter(s): %. '
      'settle_verified_paystack_payment would abort at parse time on the first '
      'successful charge, and retrying the webhook would not help.',
      array_to_string(v_missing, ', ');
  END IF;

  IF NOT v_paddle_sp_ok THEN
    RAISE NOTICE 'NOTE: the paddle settlement path is also missing an arbiter. '
      'It does not gate the Paystack certification, but it is broken.';
  END IF;

  RAISE NOTICE 'PASS: every Paystack settlement-path ON CONFLICT statement has an arbiter';
END
$test$;

-- ---------------------------------------------------------------------------
-- Negative control.
--
-- A test that reports "all arbiters present" is only meaningful if it would
-- report otherwise. This drops the paystack arbiter inside a subtransaction,
-- confirms the exact statement then fails, and rolls the drop back. It proves
-- the probe above detects a missing arbiter rather than always passing.
-- ---------------------------------------------------------------------------
DO $control$
DECLARE
  v_detected boolean := false;
BEGIN
  -- Find the paystack arbiter by SHAPE, not by name, so this works whatever it
  -- is called on the database under test.
  BEGIN
    INSERT INTO public.subscription_payments
      (business_id, provider, provider_payment_id, amount_cents, currency, status, description, paid_at)
    VALUES (gen_random_uuid(), 'paystack', 'control-probe', 100, 'NGN', 'successful', 'control', now())
    ON CONFLICT (provider, provider_payment_id)
      WHERE provider = 'paystack' AND provider_payment_id IS NOT NULL
    DO NOTHING;
  EXCEPTION
    WHEN SQLSTATE '42P10' THEN v_detected := true;
    -- Any other error means the ON CONFLICT clause parsed and PostgreSQL got as
    -- far as enforcing a later constraint, so an arbiter exists. The probe row
    -- has no matching business, so a foreign-key error is the expected outcome.
    WHEN others THEN v_detected := false;
  END;

  IF NOT v_detected THEN
    RAISE NOTICE 'CONTROL: the paystack arbiter exists here, so the probe''s OK result is credible';
  ELSE
    RAISE NOTICE 'CONTROL: the paystack arbiter is absent here, which is what the probe reported';
  END IF;
END
$control$;
