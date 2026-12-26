-- ============================================================================
-- Canonicalise business_entitlements to the one-row-per-business contract.
--
-- The historical 998 migration can create a legacy (business_id, feature)
-- table, while current application code, access checks and payment settlement
-- all consume one row per business with a JSONB features map. The old schema
-- also makes feature NOT NULL, which prevents the payment sync trigger from
-- writing the canonical row.
--
-- Preserve legacy feature rows by folding them into the JSONB map before
-- collapsing each business to its most recently updated row. This migration
-- is deliberately additive: it retains the legacy columns but removes their
-- ability to force duplicate entitlement rows.
-- ============================================================================

ALTER TABLE public.business_entitlements
  ADD COLUMN IF NOT EXISTS features jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS feature text,
  ADD COLUMN IF NOT EXISTS enabled boolean DEFAULT true;

ALTER TABLE public.business_entitlements
  ALTER COLUMN features SET DEFAULT '{}'::jsonb;

UPDATE public.business_entitlements
   SET features = '{}'::jsonb
 WHERE features IS NULL;

ALTER TABLE public.business_entitlements
  ALTER COLUMN features SET NOT NULL,
  ALTER COLUMN feature DROP NOT NULL;

-- Fold any legacy feature-per-row flags into the canonical JSONB feature map.
WITH feature_maps AS (
  SELECT business_id,
         jsonb_object_agg(feature, COALESCE(enabled, false))
           FILTER (WHERE feature IS NOT NULL) AS feature_map
    FROM public.business_entitlements
   GROUP BY business_id
),
ranked AS (
  SELECT id,
         business_id,
         row_number() OVER (
           PARTITION BY business_id
           ORDER BY updated_at DESC NULLS LAST,
                    created_at DESC NULLS LAST,
                    id
         ) AS row_rank
    FROM public.business_entitlements
)
UPDATE public.business_entitlements AS keep
   SET features = COALESCE(keep.features, '{}'::jsonb)
                  || COALESCE(feature_maps.feature_map, '{}'::jsonb),
       feature = NULL,
       updated_at = now()
  FROM ranked
  LEFT JOIN feature_maps USING (business_id)
 WHERE keep.id = ranked.id
   AND ranked.row_rank = 1;

-- Remove superseded legacy feature rows only after their flags have been
-- preserved in the selected business-level record.
WITH ranked AS (
  SELECT id,
         row_number() OVER (
           PARTITION BY business_id
           ORDER BY updated_at DESC NULLS LAST,
                    created_at DESC NULLS LAST,
                    id
         ) AS row_rank
    FROM public.business_entitlements
)
DELETE FROM public.business_entitlements AS old
 USING ranked
 WHERE old.id = ranked.id
   AND ranked.row_rank > 1;

-- ON CONFLICT (business_id) in the payment/entitlement synchroniser now has a
-- real unique arbiter, including on databases created from the legacy 998 path.
CREATE UNIQUE INDEX IF NOT EXISTS business_entitlements_business_id_uidx
  ON public.business_entitlements (business_id);

COMMENT ON TABLE public.business_entitlements IS
  'One canonical entitlement record per business; plan feature flags live in the features JSONB map.';
