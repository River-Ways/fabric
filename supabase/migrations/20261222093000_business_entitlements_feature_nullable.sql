-- business_entitlements is one row per business: the sync trigger uses
-- ON CONFLICT (business_id) and resolve_plan_tier selects a single row.
--
-- `feature` is vestigial from an earlier per-feature design. It is NOT NULL
-- with no default, and sync_entitlement_from_subscription does not supply it,
-- so every active subscription raised:
--   null value in column "feature" ... violates not-null constraint
--
-- Drop the constraint rather than defaulting to 'plan': a default would
-- manufacture a value with no established meaning. Existing values are
-- preserved untouched; no rows are rewritten.
ALTER TABLE public.business_entitlements ALTER COLUMN feature DROP NOT NULL;

DO $guard$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = 'business_entitlements'
       AND column_name = 'feature' AND is_nullable = 'NO'
  ) THEN
    RAISE EXCEPTION 'business_entitlements.feature is still NOT NULL';
  END IF;
  RAISE NOTICE 'ok: business_entitlements.feature is nullable; existing values preserved';
END $guard$;
