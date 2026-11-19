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


-- Import legacy business logos into the governed asset library as drafts.
INSERT INTO public.brand_assets (
  business_id, name, asset_type, file_url, approval_status, license_status,
  version, is_primary, tags
)
SELECT b.business_id, v.name, 'logo', v.file_url, 'draft', 'unknown',
       1, v.is_primary, v.tags
FROM public.business_branding b
CROSS JOIN LATERAL (
  VALUES
    ('Primary logo', b.logo_url, true, ARRAY['logo','legacy']::text[]),
    ('Dark logo', b.logo_dark_url, false, ARRAY['logo_dark','legacy']::text[]),
    ('Favicon', b.favicon_url, false, ARRAY['favicon','legacy']::text[])
) AS v(name, file_url, is_primary, tags)
WHERE v.file_url IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.brand_assets a
    WHERE a.business_id = b.business_id AND a.file_url = v.file_url
  );

-- A logo becomes active only after an authorized reviewer approves it.
CREATE OR REPLACE FUNCTION public.set_active_brand_asset(p_asset_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_asset public.brand_assets%ROWTYPE;
  v_kind TEXT;
BEGIN
  SELECT * INTO v_asset
  FROM public.brand_assets
  WHERE id = p_asset_id
  FOR UPDATE;

  IF NOT FOUND OR v_asset.asset_type <> 'logo'
     OR v_asset.approval_status <> 'approved'
     OR v_asset.file_url IS NULL THEN
    RAISE EXCEPTION 'Only approved logo assets can be activated' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = v_asset.business_id
      AND ab.access_role IN ('owner', 'manager', 'group_owner', 'group_admin')
  ) THEN
    RAISE EXCEPTION 'Brand administration permission required' USING ERRCODE = '42501';
  END IF;

  v_kind := CASE
    WHEN COALESCE(v_asset.tags, '{}'::text[]) @> ARRAY['logo_dark'] THEN 'logo_dark'
    WHEN COALESCE(v_asset.tags, '{}'::text[]) @> ARRAY['favicon'] THEN 'favicon'
    ELSE 'logo'
  END;

  IF v_kind = 'logo' THEN
    UPDATE public.brand_assets
    SET is_primary = false
    WHERE business_id = v_asset.business_id
      AND asset_type = 'logo'
      AND COALESCE(tags, '{}'::text[]) @> ARRAY['logo'];
    UPDATE public.brand_assets SET is_primary = true WHERE id = v_asset.id;
  END IF;

  INSERT INTO public.business_branding (business_id, logo_url, logo_dark_url, favicon_url)
  VALUES (
    v_asset.business_id,
    CASE WHEN v_kind = 'logo' THEN v_asset.file_url END,
    CASE WHEN v_kind = 'logo_dark' THEN v_asset.file_url END,
    CASE WHEN v_kind = 'favicon' THEN v_asset.file_url END
  )
  ON CONFLICT (business_id) DO UPDATE SET
    logo_url = COALESCE(EXCLUDED.logo_url, business_branding.logo_url),
    logo_dark_url = COALESCE(EXCLUDED.logo_dark_url, business_branding.logo_dark_url),
    favicon_url = COALESCE(EXCLUDED.favicon_url, business_branding.favicon_url),
    updated_at = NOW();
END;
$$;

REVOKE ALL ON FUNCTION public.set_active_brand_asset(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_active_brand_asset(UUID) TO authenticated;
