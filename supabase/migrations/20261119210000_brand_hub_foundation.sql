-- Brand Hub: governed asset library, brand voice and compliance metadata.

ALTER TABLE public.business_branding
  ADD COLUMN IF NOT EXISTS brand_voice TEXT,
  ADD COLUMN IF NOT EXISTS brand_guidelines TEXT,
  ADD COLUMN IF NOT EXISTS messaging_pillars JSONB NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE public.brand_assets
  ADD COLUMN IF NOT EXISTS storage_path TEXT,
  ADD COLUMN IF NOT EXISTS approval_status TEXT NOT NULL DEFAULT 'draft',
  ADD COLUMN IF NOT EXISTS approved_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT,
  ADD COLUMN IF NOT EXISTS license_status TEXT NOT NULL DEFAULT 'unknown',
  ADD COLUMN IF NOT EXISTS license_source TEXT,
  ADD COLUMN IF NOT EXISTS license_expires_at TIMESTAMPTZ;

ALTER TABLE public.brand_assets
  DROP CONSTRAINT IF EXISTS brand_assets_approval_status_check,
  ADD CONSTRAINT brand_assets_approval_status_check
    CHECK (approval_status IN ('draft', 'in_review', 'approved', 'rejected')),
  DROP CONSTRAINT IF EXISTS brand_assets_license_status_check,
  ADD CONSTRAINT brand_assets_license_status_check
    CHECK (license_status IN ('unknown', 'owned', 'licensed', 'public_domain', 'restricted'));

CREATE INDEX IF NOT EXISTS idx_brand_assets_business_type_status
  ON public.brand_assets (business_id, asset_type, approval_status, created_at DESC);

-- Remove the permissive 003 policy. PostgreSQL permissive policies OR together,
-- so the old same-business FOR ALL policy bypassed the later owner/manager rule.
DROP POLICY IF EXISTS "Brand assets same business" ON public.brand_assets;
DROP POLICY IF EXISTS "Brand assets view" ON public.brand_assets;
DROP POLICY IF EXISTS "Brand assets manage" ON public.brand_assets;

CREATE POLICY brand_assets_select_accessible_business ON public.brand_assets
  FOR SELECT TO authenticated
  USING (public.is_business_member(business_id));

CREATE POLICY brand_assets_manage_roles ON public.brand_assets
  FOR ALL TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = brand_assets.business_id
      AND ab.access_role IN ('owner', 'manager', 'group_owner', 'group_admin')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = brand_assets.business_id
      AND ab.access_role IN ('owner', 'manager', 'group_owner', 'group_admin')
  ));

DROP POLICY IF EXISTS "Branding view" ON public.business_branding;
DROP POLICY IF EXISTS "Branding manage" ON public.business_branding;

CREATE POLICY business_branding_select_accessible_business ON public.business_branding
  FOR SELECT TO authenticated
  USING (public.is_business_member(business_id));

CREATE POLICY business_branding_manage_roles ON public.business_branding
  FOR ALL TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = business_branding.business_id
      AND ab.access_role IN ('owner', 'manager', 'group_owner', 'group_admin')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = business_branding.business_id
      AND ab.access_role IN ('owner', 'manager', 'group_owner', 'group_admin')
  ));

-- Public reads remain public through the bucket. Only brand administrators may
-- create, replace or remove objects under an accessible business prefix.
DROP POLICY IF EXISTS brand_assets_member_write ON storage.objects;
DROP POLICY IF EXISTS brand_assets_storage_manage_roles ON storage.objects;
CREATE POLICY brand_assets_storage_manage_roles ON storage.objects
  FOR ALL TO authenticated
  USING (
    bucket_id = 'brand-assets'
    AND EXISTS (
      SELECT 1 FROM public.get_current_accessible_businesses() ab
      WHERE ab.business_id::text = (storage.foldername(name))[1]
        AND ab.access_role IN ('owner', 'manager', 'group_owner', 'group_admin')
    )
  )
  WITH CHECK (
    bucket_id = 'brand-assets'
    AND EXISTS (
      SELECT 1 FROM public.get_current_accessible_businesses() ab
      WHERE ab.business_id::text = (storage.foldername(name))[1]
        AND ab.access_role IN ('owner', 'manager', 'group_owner', 'group_admin')
    )
  );
