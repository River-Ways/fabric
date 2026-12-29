-- Canonicalize the legacy shadowed entitlement column without changing
-- Avenize's one-row-per-business plan/feature-map model.
--
-- business_entitlements.features (JSONB) is the canonical feature map used by
-- has_feature(), can_access_module(), and workspace plan gating. The legacy
-- scalar "feature" column was introduced by a second, incompatible historical
-- per-feature table declaration. It must not block subscription activation.
--
-- Preserve the column and its existing values for compatibility; only remove
-- the obsolete NOT NULL requirement. This is forward-only and idempotent.

DO $canonical_entitlement_feature$
DECLARE
  v_attnotnull boolean;
BEGIN
  IF to_regclass('public.business_entitlements') IS NULL THEN
    RAISE EXCEPTION 'Canonical entitlement table public.business_entitlements is missing';
  END IF;

  SELECT a.attnotnull
    INTO v_attnotnull
    FROM pg_attribute a
   WHERE a.attrelid = 'public.business_entitlements'::regclass
     AND a.attname = 'feature'
     AND a.attnum > 0
     AND NOT a.attisdropped;

  IF FOUND AND v_attnotnull THEN
    ALTER TABLE public.business_entitlements
      ALTER COLUMN feature DROP NOT NULL;
  END IF;
END
$canonical_entitlement_feature$;

DO $canonical_entitlement_feature_comment$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name = 'business_entitlements'
       AND column_name = 'feature'
  ) THEN
    COMMENT ON COLUMN public.business_entitlements.feature IS
      'Legacy compatibility field from the superseded per-feature entitlement schema. Canonical plan feature access is stored in the features JSONB map; this scalar field is intentionally nullable.';
  END IF;
END
$canonical_entitlement_feature_comment$;
