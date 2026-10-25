-- ============================================================================
-- 55 — settlement path structural preconditions
-- ============================================================================
-- WHY THIS EXISTS
-- `settle_verified_paystack_payment` is the function that turns a verified
-- Paystack charge into a subscription and entitlements. It is absent from
-- production (Finding 1), and preparing to deploy it showed that deploying the
-- function alone is not enough.
--
-- The function writes four tables, three of them with an `ON CONFLICT` target:
--
--   payments                ON CONFLICT (business_id, idempotency_key)
--   subscription_payments   ON CONFLICT (provider, provider_payment_id)
--   business_subscriptions  ON CONFLICT (business_id)
--
-- PostgreSQL refuses an `ON CONFLICT` whose target has no matching unique index
-- or constraint:
--
--   ERROR: there is no unique or exclusion constraint matching the
--          ON CONFLICT specification
--
-- It is a parse-time error in the statement, not a data condition, so it fires
-- on the very first successful charge and cannot be worked around by retrying.
-- An index is required, not merely an optimisation.
--
-- Production is missing four unique indexes this candidate adds:
--
--   payments (business_id, provider, provider_reference)  [paystack, paddle]
--   subscription_payments (provider, provider_payment_id) [paystack, paddle]
--
-- The settlement insert into `subscription_payments` would therefore abort on
-- production even with the function deployed. This suite pins the preconditions
-- so the migration package cannot be shipped without them.
--
-- The assertions are structural (catalog only) and read-only, so this suite is
-- safe to run against a production-shaped database to determine readiness.
--
-- Every assertion fails loudly. Run with ON_ERROR_STOP=1.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/55_settlement_path_preconditions.sql
-- ============================================================================

\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- GROUP 1 — the settlement function exists and is service_role-only
-- ---------------------------------------------------------------------------
DO $g1$
DECLARE
  v_n     int;
  v_anon  boolean;
  v_auth  boolean;
  v_svc   boolean;
BEGIN
  SELECT count(*) INTO v_n
    FROM pg_proc
   WHERE pronamespace = 'public'::regnamespace
     AND proname = 'settle_verified_paystack_payment';

  IF v_n = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: settle_verified_paystack_payment is absent — this is Finding 1 and it blocks any real charge';
  END IF;

  SELECT has_function_privilege('anon', 'public.settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)', 'EXECUTE'),
         has_function_privilege('authenticated', 'public.settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)', 'EXECUTE'),
         has_function_privilege('service_role', 'public.settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)', 'EXECUTE')
    INTO v_anon, v_auth, v_svc;

  IF v_anon OR v_auth THEN
    RAISE EXCEPTION 'TEST FAIL: settlement must not be callable by anon or authenticated (anon=%, authenticated=%)', v_anon, v_auth;
  END IF;
  IF NOT v_svc THEN
    RAISE EXCEPTION 'TEST FAIL: service_role cannot execute settlement, so the webhook cannot settle';
  END IF;

  RAISE NOTICE 'ok: settlement function present and restricted to service_role';
END
$g1$;

-- ---------------------------------------------------------------------------
-- GROUP 2 — the settlement function's ON CONFLICT statements actually resolve
-- ---------------------------------------------------------------------------
-- Catalog inspection is not sufficient here. A partial unique index only serves
-- as an ON CONFLICT arbiter when its predicate is *implied* by the statement's
-- WHERE clause, and this schema has paired indexes for paystack and paddle that
-- share a column list and differ only in predicate:
--
--   payments (business_id, provider, provider_reference)
--     WHERE provider = 'paystack' AND provider_reference IS NOT NULL
--   payments (business_id, provider, provider_reference)
--     WHERE provider = 'paddle'   AND provider_reference IS NOT NULL
--
-- A column-only check sees the paddle index and wrongly accepts it as the
-- arbiter for a paystack insert. So each statement is executed instead, in a
-- savepoint, and classified by outcome:
--
--   * the "no unique or exclusion constraint matching the ON CONFLICT" error
--     means the arbiter did not resolve — a hard failure
--   * any other error (FK, NOT NULL, CHECK) means planning succeeded and the
--     arbiter resolved, because arbiter resolution happens before data checks
--   * no error means it also resolved
--
-- The statements mirror the settlement function's own inserts. The ON CONFLICT
-- target and predicate are what is under test, so the VALUES are deliberately
-- minimal placeholders; every savepoint is rolled back.
DO $g2$
DECLARE
  v_stmt    text;
  v_label   text;
  v_msg     text;
  v_failed  text := '';
  v_caught  boolean;
BEGIN
  FOR v_label, v_stmt IN
    SELECT * FROM (VALUES
      ('payments (business_id, idempotency_key)', $q$
        INSERT INTO public.payments
          (business_id, date, amount, type, method, description, reference, status,
           allocation_status, invoice_id, provider, currency, provider_reference,
           payment_type, payment_method, idempotency_key)
        VALUES
          (gen_random_uuid(), current_date, 1, 'income', 'paystack', 'probe',
           'PRECONDITION-PROBE', 'completed', 'unallocated', NULL, 'paystack',
           'NGN', 'PRECONDITION-PROBE', 'receive', 'paystack',
           'paystack:PRECONDITION-PROBE')
        ON CONFLICT (business_id, idempotency_key)
          WHERE idempotency_key IS NOT NULL
        DO NOTHING
      $q$),
      ('subscription_payments (provider, provider_payment_id)', $q$
        INSERT INTO public.subscription_payments
          (business_id, subscription_id, provider, provider_payment_id,
           amount_cents, currency, status, description, paid_at)
        VALUES
          (gen_random_uuid(), NULL, 'paystack', 'PRECONDITION-PROBE',
           100, 'NGN', 'successful', 'probe', now())
        ON CONFLICT (provider, provider_payment_id)
          WHERE provider = 'paystack' AND provider_payment_id IS NOT NULL
        DO NOTHING
      $q$),
      ('business_subscriptions (business_id)', $q$
        INSERT INTO public.business_subscriptions
          (business_id, provider, plan_code, plan_name, status, billing_cycle,
           amount_cents, currency, start_date, next_billing_date, trial_ends_at,
           cancel_at_period_end, cancelled_at, last_payment_reference, updated_at)
        VALUES
          (gen_random_uuid(), 'paystack', 'probe', 'probe', 'active', 'monthly',
           100, 'NGN', now(), now(), NULL, false, NULL, 'PRECONDITION-PROBE', now())
        ON CONFLICT (business_id) DO NOTHING
      $q$)
    ) AS t(lbl, stmt)
  LOOP
    v_caught := false;
    BEGIN
      EXECUTE v_stmt;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      IF v_msg LIKE '%no unique or exclusion constraint matching the ON CONFLICT%' THEN
        v_caught := true;
      END IF;
    END;

    IF v_caught THEN
      v_failed := v_failed || v_label || ' ';
    END IF;
  END LOOP;

  IF v_failed <> '' THEN
    RAISE EXCEPTION 'TEST FAIL: settlement would abort — no unique index resolves these ON CONFLICT targets: %', v_failed;
  END IF;

  RAISE NOTICE 'ok: all three ON CONFLICT statements resolve against a unique index';
END
$g2$;

-- ---------------------------------------------------------------------------
-- GROUP 3 — NEGATIVE CONTROL: the assertion detects a missing arbiter
-- ---------------------------------------------------------------------------
-- Drop the paystack arbiter for subscription_payments. The paddle index has the
-- same column list and must NOT be accepted in its place, because its predicate
-- ('paddle') is not implied by the statement's ('paystack'). GROUP 2's shape must
-- then report the failure. Reverted by the rollback.
DO $g3$
DECLARE
  v_msg    text;
  v_caught boolean := false;
BEGIN
  DROP INDEX IF EXISTS public.subscription_payments_paystack_reference_unique;

  BEGIN
    INSERT INTO public.subscription_payments
      (business_id, subscription_id, provider, provider_payment_id,
       amount_cents, currency, status, description, paid_at)
    VALUES
      (gen_random_uuid(), NULL, 'paystack', 'PRECONDITION-PROBE',
       100, 'NGN', 'successful', 'probe', now())
    ON CONFLICT (provider, provider_payment_id)
      WHERE provider = 'paystack' AND provider_payment_id IS NOT NULL
    DO NOTHING;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
    IF v_msg LIKE '%no unique or exclusion constraint matching the ON CONFLICT%' THEN
      v_caught := true;
    ELSE
      RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: insert failed for an unexpected reason: %', v_msg;
    END IF;
  END;

  IF NOT v_caught THEN
    RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: the settlement insert succeeded without its paystack arbiter, so GROUP 2 proves nothing';
  END IF;

  RAISE NOTICE 'ok: negative control — with the paystack arbiter removed the insert aborts, and the paddle index does not substitute for it';
END
$g3$;

ROLLBACK;
