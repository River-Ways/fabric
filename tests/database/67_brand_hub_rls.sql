-- Brand Hub schema and RLS contract.

DO $$
DECLARE
  v_name TEXT;
  v_policy RECORD;
  v_expression TEXT;
  v_required TEXT[] := ARRAY[
    'brand_assets_select_accessible_business',
    'brand_assets_manage_roles',
    'business_branding_select_accessible_business',
    'business_branding_manage_roles'
  ];
BEGIN
  FOREACH v_name IN ARRAY v_required LOOP
    SELECT policyname, concat_ws(' ', qual, with_check) AS expression
    INTO v_policy
    FROM pg_policies
    WHERE schemaname='public' AND policyname=v_name;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'FAIL: Brand Hub policy missing: %', v_name;
    END IF;
    v_expression := lower(v_policy.expression);
    IF position('is_business_member' IN v_expression) = 0
       AND position('get_current_accessible_businesses' IN v_expression) = 0 THEN
      RAISE EXCEPTION 'FAIL: Brand Hub policy % lacks canonical business scope', v_name;
    END IF;
  END LOOP;

  FOREACH v_name IN ARRAY ARRAY['brand_assets_manage_roles','business_branding_manage_roles'] LOOP
    SELECT concat_ws(' ', qual, with_check) INTO v_expression
    FROM pg_policies
    WHERE schemaname='public' AND policyname=v_name;
    IF position('group_owner' IN lower(v_expression)) = 0
       OR position('group_admin' IN lower(v_expression)) = 0
       OR position('owner' IN lower(v_expression)) = 0
       OR position('manager' IN lower(v_expression)) = 0 THEN
      RAISE EXCEPTION 'FAIL: Brand Hub management policy % does not enforce approved brand-admin roles', v_name;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='brand_assets'
      AND policyname IN ('Brand assets same business','Brand assets manage')
  ) THEN
    RAISE EXCEPTION 'FAIL: permissive legacy brand asset policy still bypasses manager-only writes';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='storage' AND tablename='objects'
      AND policyname='brand_assets_storage_manage_roles'
      AND qual ILIKE '%get_current_accessible_businesses%'
      AND with_check ILIKE '%get_current_accessible_businesses%'
  ) THEN
    RAISE EXCEPTION 'FAIL: brand-assets storage writes are not scoped to accessible brand admins';
  END IF;

  FOREACH v_name IN ARRAY ARRAY[
    'storage_path','approval_status','approved_by','approved_at',
    'rejection_reason','license_status','license_source','license_expires_at'
  ] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema='public' AND table_name='brand_assets' AND column_name=v_name
    ) THEN
      RAISE EXCEPTION 'FAIL: Brand Hub asset compliance column missing: %', v_name;
    END IF;
  END LOOP;

  FOREACH v_name IN ARRAY ARRAY['brand_voice','brand_guidelines','messaging_pillars'] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema='public' AND table_name='business_branding' AND column_name=v_name
    ) THEN
      RAISE EXCEPTION 'FAIL: Brand Hub identity field missing: %', v_name;
    END IF;
  END LOOP;
END
$$;
