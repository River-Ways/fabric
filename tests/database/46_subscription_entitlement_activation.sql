-- Regression: an active subscription must actually activate its entitlement.
--
-- THE DEFECT THIS LOCKS
-- business_entitlements carried both the live plan-level shape
-- (plan/features, one row per business via UNIQUE(business_id)) and the
-- abandoned per-feature shape (feature TEXT NOT NULL) from 998's shadow
-- definition. Because `feature` was NOT NULL with no default, the
-- subscription-activation trigger
--
--   sync_entitlement_from_subscription()
--     insert into business_entitlements (business_id, plan, features, updated_at)
--
-- aborted with 23502. A customer could complete checkout and still not be
-- granted access, and nothing surfaced an error to them.
--
-- WHY THIS TEST WRITES THROUGH THE TRIGGER RATHER THAN CHECKING THE COLUMN
-- Asserting `feature` is nullable would pass on any database where the column
-- was simply never created, and would not prove the customer-facing outcome.
-- The acceptance criterion is the OUTCOME: insert the subscription the payment
-- path inserts, and assert the entitlement row appears.
--
-- Re-runnable: creates its own org/business and removes them at the end.

\set ON_ERROR_STOP on

DO $test$
DECLARE
  v_org uuid := gen_random_uuid();
  v_biz uuid := gen_random_uuid();
  v_ent RECORD;
BEGIN
  INSERT INTO public.organizations(id, name) VALUES (v_org, 'entitlement-regression');
  INSERT INTO public.businesses(id, name, organization_id)
  VALUES (v_biz, 'entitlement-regression', v_org);

  -- Exactly what the settlement path inserts on a verified payment.
  INSERT INTO public.business_subscriptions(
    business_id, provider, plan_code, plan_name, status, billing_cycle,
    amount_cents, currency, start_date, cancel_at_period_end
  ) VALUES (
    v_biz, 'paystack', 'starter', 'Starter', 'active', 'monthly',
    1500000, 'NGN', now(), false
  );

  SELECT plan, features IS NOT NULL AS has_features, COALESCE(enabled, true) AS enabled
    INTO v_ent
    FROM public.business_entitlements
   WHERE business_id = v_biz;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'FAIL: active subscription did not create an entitlement row (the plan-level insert is still blocked)';
  END IF;

  IF v_ent.plan IS DISTINCT FROM 'starter' THEN
    RAISE EXCEPTION 'FAIL: entitlement plan is % (expected starter)', v_ent.plan;
  END IF;

  IF NOT v_ent.has_features THEN
    RAISE EXCEPTION 'FAIL: entitlement features were not populated from the plan';
  END IF;

  -- Cancellation must also resolve without the NOT NULL constraint biting the
  -- UPDATE path.
  UPDATE public.business_subscriptions
     SET status = 'cancelled'
   WHERE business_id = v_biz;

  SELECT plan INTO v_ent FROM public.business_entitlements WHERE business_id = v_biz;
  IF v_ent.plan IS DISTINCT FROM 'free' THEN
    RAISE EXCEPTION
      'FAIL: cancelling a subscription left plan=% (expected free)', v_ent.plan;
  END IF;

  DELETE FROM public.business_entitlements WHERE business_id = v_biz;
  DELETE FROM public.business_subscriptions WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM public.organizations WHERE id = v_org;

  RAISE NOTICE 'PASS: subscription activation writes the entitlement, cancellation downgrades it';
END $test$;
