-- Fix: an active subscription could not activate its entitlement.
--
-- THE DEFECT
-- public.business_entitlements carries BOTH shapes of the entitlements model:
--
--   plan / features JSONB   -- one row per BUSINESS (plan-level). This is the
--                              live model: UNIQUE(business_id) enforces exactly
--                              one row per business, and every writer in the
--                              chain uses it.
--   feature TEXT NOT NULL   -- the abandoned one-row-per-FEATURE model, left
--                              behind by the shadow definition in
--                              998_create_all_missing_tables.sql (line 59).
--
-- Because `feature` is NOT NULL with no default, any insert that does not name
-- it aborts. The subscription-activation trigger is exactly such a writer:
--
--   public.sync_entitlement_from_subscription()
--     insert into public.business_entitlements (business_id, plan, features, updated_at)
--     values (...)
--     on conflict (business_id) do update ...
--
-- MEASURED (fresh chain, no other change):
--   insert into business_subscriptions(...) status='active'
--     -> ERROR 23502 null value in column "feature" ... violates not-null constraint
--
-- So a customer could pay successfully and still not be granted access: the
-- entitlement row was never written. That is a revenue-affecting defect, not a
-- cosmetic one. The same failure hits the `cancelled`/`expired` branch's UPDATE
-- path only indirectly, and any other plan-level writer.
--
-- THE FIX
-- Drop NOT NULL on `feature`. The column is kept rather than dropped, so a
-- legacy reader that selects it keeps working; only the impossible requirement
-- to supply a value for a model the product no longer uses is removed.
--
-- WHY NOT POPULATE `feature` INSTEAD
-- `feature` is vestigial, verified two ways: no writer in the chain ever
-- inserts a per-feature row (grep for `business_entitlements(business_id,
-- feature` finds none), and UNIQUE(business_id) makes a per-feature row set
-- impossible. Populating it would invent data to satisfy a constraint that
-- should not exist, and would keep the contradiction in place.
--
-- Idempotent: DROP NOT NULL is naturally idempotent, and the table is guarded
-- so a database shape without it is skipped rather than fatal.
--
-- ORDERING: this sorts after 998, so it is the final word on the column. A
-- dated file would be reverted by 998's own CREATE TABLE IF NOT EXISTS no-op
-- plus the shadow ALTERs.

DO $fix$
BEGIN
  IF to_regclass('public.business_entitlements') IS NULL THEN
    RETURN;
  END IF;

  -- Only drop the constraint if the column exists and is actually NOT NULL, so
  -- re-running is a no-op and the notice stays meaningful.
  IF EXISTS (
    SELECT 1
    FROM pg_attribute
    WHERE attrelid = 'public.business_entitlements'::regclass
      AND attname = 'feature'
      AND attnotnull
  ) THEN
    ALTER TABLE public.business_entitlements ALTER COLUMN feature DROP NOT NULL;
    RAISE NOTICE 'business_entitlements.feature: dropped NOT NULL';
  END IF;
END $fix$;

-- Assert the plan-level model is now writable. This is the exact statement the
-- subscription-activation trigger performs, so a regression fails here rather
-- than at the moment a paying customer's entitlement is meant to appear.
DO $verify$
DECLARE
  v_org uuid := gen_random_uuid();
  v_biz uuid := gen_random_uuid();
BEGIN
  IF to_regclass('public.business_entitlements') IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO public.organizations(id, name) VALUES (v_org, 'entitlement-fix-probe');
  INSERT INTO public.businesses(id, name, organization_id) VALUES (v_biz, 'entitlement-fix-probe', v_org);

  BEGIN
    INSERT INTO public.business_entitlements (business_id, plan, features, updated_at)
    VALUES (v_biz, 'starter', public.get_plan_features('starter'), now())
    ON CONFLICT (business_id) DO UPDATE SET
      plan = excluded.plan,
      features = excluded.features,
      updated_at = now();
  EXCEPTION WHEN not_null_violation THEN
    RAISE EXCEPTION
      'entitlement activation still blocked: % (%)', sqlerrm, sqlstate;
  END;

  -- Roll the probe back out; this migration must not leave fixtures behind.
  DELETE FROM public.business_entitlements WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM public.organizations WHERE id = v_org;
END $verify$;
