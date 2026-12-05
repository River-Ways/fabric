-- Final onboarding RPC closure.
-- zzz_auth_protocol_repair.sql is intentionally retained for its auth
-- protocol repair, but it redefines create_business_and_owner using the
-- businesses table defaults (USD / NULL locale). Reassert the canonical
-- organization-derived locale-aware implementation after every legacy z*
-- migration so the final runtime definition matches the Customer One contract.

CREATE OR REPLACE FUNCTION public.create_business_and_owner(
  p_business_name text,
  p_industry text DEFAULT NULL::text,
  p_staff_name text DEFAULT NULL::text,
  p_job_title text DEFAULT NULL::text
)
RETURNS TABLE(p_business_id uuid, p_staff_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_user_email text;
  v_org_id uuid;
  v_business_id uuid;
  v_staff_id uuid;
  v_existing_business uuid;
  v_country_code text;
  v_currency_code text;
  v_timezone text;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF nullif(trim(coalesce(p_business_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Business name is required' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

  SELECT s.business_id
    INTO v_existing_business
  FROM public.staff s
  WHERE s.user_id = v_user_id
  ORDER BY s.created_at ASC
  LIMIT 1;

  IF v_existing_business IS NOT NULL THEN
    RAISE EXCEPTION 'User already belongs to a business';
  END IF;

  SELECT u.email INTO v_user_email
  FROM auth.users u
  WHERE u.id = v_user_id;
  v_user_email := coalesce(nullif(trim(v_user_email), ''), nullif(trim(auth.jwt() ->> 'email'), ''), '');

  IF v_user_email = '' THEN
    RAISE EXCEPTION 'Authenticated account has no email address' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.organizations (name)
  VALUES (trim(p_business_name))
  RETURNING id INTO v_org_id;

  SELECT
    coalesce(nullif(upper(trim(o.country_code)), ''), 'NG'),
    coalesce(nullif(upper(trim(o.default_currency_code)), ''), 'NGN'),
    coalesce(nullif(trim(o.default_timezone), ''), 'Africa/Lagos')
  INTO v_country_code, v_currency_code, v_timezone
  FROM public.organizations o
  WHERE o.id = v_org_id;

  INSERT INTO public.businesses (
    name, industry, organization_id, entity_type, base_currency,
    operating_country_code, legal_country_code, timezone,
    country_source, locale
  )
  VALUES (
    trim(p_business_name),
    nullif(trim(p_industry), ''),
    v_org_id,
    'company',
    v_currency_code,
    v_country_code,
    v_country_code,
    v_timezone,
    'organization_default',
    CASE WHEN v_country_code = 'NG' THEN 'en-NG' ELSE NULL END
  )
  RETURNING id INTO v_business_id;

  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active)
  VALUES (v_org_id, v_user_id, 'group_owner', true)
  ON CONFLICT (organization_id, user_id) DO UPDATE
    SET role = 'group_owner', is_active = true, updated_at = now();

  INSERT INTO public.staff (
    business_id, user_id, name, full_name, email, role, job_title,
    member_kind, onboarding_completed, is_active, active
  )
  VALUES (
    v_business_id,
    v_user_id,
    coalesce(nullif(trim(p_staff_name), ''), v_user_email),
    nullif(trim(p_staff_name), ''),
    v_user_email,
    'owner',
    coalesce(nullif(trim(p_job_title), ''), 'Owner'),
    'owner',
    true,
    true,
    true
  )
  RETURNING id INTO v_staff_id;

  -- The earlier on_business_created trigger may have created #general before
  -- the owner staff row existed. Upsert the creator after the FK target exists.
  INSERT INTO public.channels (business_id, name, description, type, created_by)
  VALUES (
    v_business_id,
    'general',
    'Company-wide announcements and updates',
    'public',
    v_staff_id
  )
  ON CONFLICT (business_id, name) DO UPDATE
    SET created_by = EXCLUDED.created_by,
        updated_at = now();

  INSERT INTO public.channel_members (channel_id, staff_id, role)
  SELECT c.id, v_staff_id, 'owner'
  FROM public.channels c
  WHERE c.business_id = v_business_id
    AND c.name = 'general'
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  RETURN QUERY SELECT v_business_id, v_staff_id;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.create_business_and_owner(text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_business_and_owner(text, text, text, text) TO authenticated;

COMMENT ON FUNCTION public.create_business_and_owner(text, text, text, text)
IS 'Final locale-aware onboarding RPC: creates organization-derived business country/currency/timezone, owner memberships and owner-created #general channel after all legacy migrations.';

NOTIFY pgrst, 'reload schema';
