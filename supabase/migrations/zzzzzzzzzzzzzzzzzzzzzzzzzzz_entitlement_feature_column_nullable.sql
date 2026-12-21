-- Repair the legacy per-feature column that blocks first entitlement creation.
--
-- The canonical model stores one entitlement row per business (business_id UNIQUE)
-- with the complete feature set in JSONB. The subscription sync trigger inserts
-- business_id, plan, features and updated_at; it intentionally does not populate
-- the obsolete per-feature `feature` column.
--
-- This migration is additive and idempotent. It preserves the column and all
-- existing values while allowing canonical one-row-per-business inserts.

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'business_entitlements'
      AND column_name = 'feature'
      AND is_nullable = 'NO'
  ) THEN
    ALTER TABLE public.business_entitlements
      ALTER COLUMN feature DROP NOT NULL;
  END IF;
END
$$;
