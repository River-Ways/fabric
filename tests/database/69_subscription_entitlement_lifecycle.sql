-- Subscription -> entitlement lifecycle regression.
-- Exercises first-row creation for every paid plan, upgrade, cancellation and
-- reactivation with the real subscription/entitlement triggers enabled.
-- Run with psql -v ON_ERROR_STOP=1. All fixture writes are rolled back.

BEGIN;

INSERT INTO auth.users(id, email)
VALUES ('69000000-0000-0000-0000-0000000000a1', 'sub@t.invalid');

INSERT INTO public.organizations(id, name)
VALUES ('69000000-0000-0000-0000-0000000000c1', 'OrgS');

INSERT INTO public.businesses(id, name, organization_id, slug)
VALUES (
  '69000000-0000-0000-0000-0000000000d1',
  'BizS',
  '69000000-0000-0000-0000-0000000000c1',
  's69'
);

DO $test$
DECLARE
  b uuid := '69000000-0000-0000-0000-0000000000d1';
  p text;
  got text;
  feats jsonb;
  entitlement_count integer;
  trigger_name text;
BEGIN
  -- Fail clearly if the test database does not have the intended canonical
  -- one-row-per-business constraint.
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint c
    WHERE c.conrelid = 'public.business_entitlements'::regclass
      AND c.contype = 'u'
      AND pg_get_constraintdef(c.oid) = 'UNIQUE (business_id)'
  ) THEN
    RAISE EXCEPTION 'FAIL: canonical UNIQUE (business_id) constraint is missing';
  END IF;

  -- Do not silently run with disabled sync or entitlement-maintenance triggers.
  FOREACH trigger_name IN ARRAY ARRAY[
    'sync_entitlement_from_subscription',
    'update_business_entitlements_updated_at',
    'trg_start_trial'
  ] LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_trigger t
      WHERE t.tgname = trigger_name
        AND t.tgrelid IN (
          'public.business_subscriptions'::regclass,
          'public.business_entitlements'::regclass
        )
        AND NOT t.tgisinternal
        AND t.tgenabled = 'O'
    ) THEN
      RAISE EXCEPTION 'FAIL: expected enabled trigger % is missing or disabled', trigger_name;
    END IF;
  END LOOP;

  -- Each paid plan must be creatable from a genuinely empty entitlement state.
  FOREACH p IN ARRAY ARRAY['starter', 'team', 'business', 'pro', 'scale'] LOOP
    DELETE FROM public.business_subscriptions WHERE business_id = b;
    DELETE FROM public.business_entitlements WHERE business_id = b;

    IF EXISTS (
      SELECT 1 FROM public.business_entitlements WHERE business_id = b
    ) THEN
      RAISE EXCEPTION 'FAIL: entitlement row remained before % activation', p;
    END IF;

    INSERT INTO public.business_subscriptions(
      business_id, plan_code, plan_name, status, amount_cents
    )
    VALUES (b, p, initcap(p), 'active', 1000);

    SELECT plan, features
      INTO got, feats
    FROM public.business_entitlements
    WHERE business_id = b;

    IF got IS DISTINCT FROM p THEN
      RAISE EXCEPTION 'FAIL: first % activation left entitlement plan=%', p, got;
    END IF;

    IF feats IS DISTINCT FROM public.get_plan_features(p) THEN
      RAISE EXCEPTION 'FAIL: % activation did not sync canonical features', p;
    END IF;

    SELECT count(*) INTO entitlement_count
    FROM public.business_entitlements
    WHERE business_id = b;

    IF entitlement_count <> 1 THEN
      RAISE EXCEPTION 'FAIL: % activation produced % entitlement rows', p, entitlement_count;
    END IF;
  END LOOP;

  -- Upgrade an existing row: starter -> pro.
  DELETE FROM public.business_subscriptions WHERE business_id = b;
  DELETE FROM public.business_entitlements WHERE business_id = b;

  INSERT INTO public.business_subscriptions(business_id, plan_code, plan_name, status)
  VALUES (b, 'starter', 'Starter', 'active');

  UPDATE public.business_subscriptions
  SET plan_code = 'pro', plan_name = 'Pro'
  WHERE business_id = b;

  SELECT plan, features INTO got, feats
  FROM public.business_entitlements
  WHERE business_id = b;

  IF got IS DISTINCT FROM 'pro'
     OR feats IS DISTINCT FROM public.get_plan_features('pro') THEN
    RAISE EXCEPTION 'FAIL: upgrade did not sync pro entitlement';
  END IF;

  -- Cancellation must downgrade access to free.
  UPDATE public.business_subscriptions
  SET status = 'cancelled'
  WHERE business_id = b;

  SELECT plan, features INTO got, feats
  FROM public.business_entitlements
  WHERE business_id = b;

  IF got IS DISTINCT FROM 'free'
     OR feats IS DISTINCT FROM public.get_plan_features('free') THEN
    RAISE EXCEPTION 'FAIL: cancellation did not downgrade entitlement to free';
  END IF;

  -- Reactivation must restore the paid entitlement.
  UPDATE public.business_subscriptions
  SET status = 'active', plan_code = 'pro', plan_name = 'Pro'
  WHERE business_id = b;

  SELECT plan, features INTO got, feats
  FROM public.business_entitlements
  WHERE business_id = b;

  IF got IS DISTINCT FROM 'pro'
     OR feats IS DISTINCT FROM public.get_plan_features('pro') THEN
    RAISE EXCEPTION 'FAIL: reactivation did not restore pro entitlement';
  END IF;

  SELECT count(*) INTO entitlement_count
  FROM public.business_entitlements
  WHERE business_id = b;

  IF entitlement_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: lifecycle ended with % entitlement rows', entitlement_count;
  END IF;
END
$test$;

SELECT 'subscription entitlement lifecycle: all assertions passed' AS result;

ROLLBACK;
