-- Restore the canonical, authorized staff-creation flows after the
-- final staff identity trigger. Only vetted SECURITY DEFINER RPCs set the
-- transaction-local context; browser callers cannot set current_user to the
-- trusted function owner.
BEGIN;

CREATE OR REPLACE FUNCTION public.create_business_and_owner(
  p_business_name TEXT,
  p_industry TEXT DEFAULT NULL,
  p_staff_name TEXT DEFAULT NULL,
  p_job_title TEXT DEFAULT NULL
) RETURNS TABLE(p_business_id UUID, p_staff_id UUID) AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_user_email TEXT;
  v_org_id UUID;
  v_business_id UUID;
  v_staff_id UUID;
  v_previous_staff_invite_context text;
BEGIN
  IF p_business_name IS NULL OR btrim(p_business_name) = '' THEN
    RAISE EXCEPTION 'Business name is required' USING ERRCODE = '23502';
  END IF;

  -- Callable only with a real session. The businesses/staff inserts key off
  -- auth.uid(); without this guard an anonymous call failed deep inside the
  -- inserts with a raw constraint error.
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  -- One user, one business through this path. Repeat onboarding attempts are
  -- recoverable client-side (the caller refreshes membership and enters /app).
  IF EXISTS (SELECT 1 FROM public.staff WHERE staff.user_id = v_user_id) THEN
    RAISE EXCEPTION 'User already belongs to a business';
  END IF;

  -- staff.email is NOT NULL; backfill from the auth account.
  SELECT u.email INTO v_user_email FROM auth.users u WHERE u.id = v_user_id;
  v_user_email := COALESCE(v_user_email, auth.jwt() ->> 'email', '');
  IF btrim(v_user_email) = '' THEN
    RAISE EXCEPTION 'An email address is required to create a business' USING ERRCODE = '23502';
  END IF;

  -- Every business belongs to an organization (organization_id NOT NULL). A
  -- founder-led business gets its own organization and the founder becomes
  -- its group_owner, matching the multi-entity foundation backfill shape.
  INSERT INTO public.organizations (name)
  VALUES (p_business_name)
  RETURNING id INTO v_org_id;

  INSERT INTO public.businesses (name, industry, organization_id, entity_type)
  VALUES (p_business_name, p_industry, v_org_id, 'company')
  RETURNING businesses.id INTO v_business_id;

  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active)
  VALUES (v_org_id, v_user_id, 'group_owner', TRUE)
  ON CONFLICT (organization_id, user_id) DO NOTHING;

  v_previous_staff_invite_context := current_setting('app.avenize_staff_invite_verified', true);
  PERFORM set_config('app.avenize_staff_invite_verified', 'true', true);

  INSERT INTO public.staff (business_id, user_id, name, full_name, email,
                            role, job_title, member_kind, onboarding_completed)
  VALUES (v_business_id, v_user_id, COALESCE(NULLIF(TRIM(p_staff_name), ''), v_user_email),
          NULLIF(TRIM(p_staff_name), ''), v_user_email, 'owner',
          COALESCE(NULLIF(TRIM(p_job_title), ''), 'Owner'), 'owner', TRUE)
  RETURNING id INTO v_staff_id;

  PERFORM set_config('app.avenize_staff_invite_verified', COALESCE(v_previous_staff_invite_context, ''), true);

  -- The on_business_created trigger ran before this staff row existed, so the
  -- owner was not auto-joined to #general. Join them now that the row exists.
  INSERT INTO public.channel_members (channel_id, staff_id, role)
  SELECT c.id, v_staff_id, 'owner' FROM public.channels c
  WHERE c.business_id = v_business_id AND c.name = 'general'
  ON CONFLICT DO NOTHING;

  RETURN QUERY SELECT v_business_id, v_staff_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp;

REVOKE EXECUTE ON FUNCTION public.create_business_and_owner(text,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_business_and_owner(text,text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_subsidiary(
  p_name TEXT,
  p_entity_type TEXT DEFAULT 'subsidiary',
  p_parent_business_id UUID DEFAULT NULL,
  p_industry TEXT DEFAULT NULL,
  p_business_model TEXT DEFAULT NULL,
  p_description TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $_function_$
DECLARE
  v_parent businesses%ROWTYPE;
  v_org_id uuid;
  v_new_biz_id uuid;
  v_creator_staff staff%ROWTYPE;
  v_is_authorized boolean := false;
  v_previous_staff_invite_context text;
  v_active_staff_count integer;
BEGIN
  IF p_name IS NULL OR btrim(p_name) = '' THEN
    RAISE EXCEPTION 'Subsidiary name is required' USING ERRCODE = '23502';
  END IF;

  IF p_entity_type IS NULL OR p_entity_type NOT IN ('subsidiary','branch','business_unit') THEN
    RAISE EXCEPTION 'Invalid entity_type. Must be subsidiary, branch, or business_unit.' USING ERRCODE = '23514';
  END IF;

  -- A user may hold staff rows in several businesses. Require an explicit
  -- parent in that case; never choose a tenant by arbitrary row order.
  SELECT count(*) INTO v_active_staff_count FROM public.get_current_staff();
  IF v_active_staff_count = 0 THEN
    RAISE EXCEPTION 'Only active business members can create subsidiaries.' USING ERRCODE = '42501';
  END IF;
  IF p_parent_business_id IS NULL AND v_active_staff_count > 1 THEN
    RAISE EXCEPTION 'Parent business must be specified when the caller belongs to multiple businesses.'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_creator_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
    AND (p_parent_business_id IS NULL OR s.business_id = p_parent_business_id)
  ORDER BY s.business_id
  LIMIT 1;
  IF NOT FOUND AND p_parent_business_id IS NOT NULL THEN
    -- An active group owner may administer a parent without a staff row in
    -- every subsidiary; use an active identity row, then authorize the parent.
    SELECT * INTO v_creator_staff
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
    ORDER BY s.business_id
    LIMIT 1;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only active business members can create subsidiaries.' USING ERRCODE = '42501';
  END IF;

  -- If a parent is specified, it must exist + the creator must be authorized
  -- over its organization. If no parent, the creator's own business becomes
  -- the parent (subsidiaries nest under the org the creator already owns).
  IF p_parent_business_id IS NOT NULL THEN
    SELECT * INTO v_parent FROM public.businesses WHERE id = p_parent_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Parent business not found' USING ERRCODE = '23503';
    END IF;
    v_org_id := v_parent.organization_id;
  ELSE
    SELECT * INTO v_parent FROM public.businesses WHERE id = v_creator_staff.business_id;
    v_org_id := v_parent.organization_id;
  END IF;

  IF v_org_id IS NULL THEN
    RAISE EXCEPTION 'Parent business has no organization. Cannot create subsidiary.' USING ERRCODE = '55000';
  END IF;

  -- Authorization: group_owner/group_admin of the org, OR owner of the parent.
  SELECT EXISTS(
    SELECT 1 FROM public.organization_memberships om
    WHERE om.organization_id = v_org_id
      AND om.user_id = auth.uid()
      AND om.is_active = true
      AND om.role IN ('group_owner','group_admin')
  ) OR EXISTS(
    SELECT 1 FROM public.staff s
    WHERE s.business_id = v_parent.id
      AND s.user_id = auth.uid()
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
      AND s.role = 'owner'
  ) INTO v_is_authorized;

  IF NOT v_is_authorized THEN
    RAISE EXCEPTION 'Not authorized to create subsidiaries in this organization.' USING ERRCODE = '42501';
  END IF;

  -- Create the subsidiary business, sharing the parent's organization.
  INSERT INTO public.businesses (name, industry, organization_id, parent_business_id, entity_type)
  VALUES (p_name, p_industry, v_org_id, v_parent.id, p_entity_type)
  RETURNING id INTO v_new_biz_id;

  -- Grant the creator an org-level membership so get_current_accessible_
  -- businesses returns the new subsidiary (they can switch into it).
  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active)
  VALUES (v_org_id, auth.uid(), 'group_admin', true)
  ON CONFLICT (organization_id, user_id) DO UPDATE SET is_active = true;

  -- Give the creator a real staff row in the new subsidiary so they can
  -- operate inside it (RLS keys off staff.business_id). UNIQUE(business_id,
  -- user_id) lets a user be staff in multiple subsidiaries.
  v_previous_staff_invite_context := current_setting('app.avenize_staff_invite_verified', true);
  PERFORM set_config('app.avenize_staff_invite_verified', 'true', true);

  INSERT INTO public.staff (business_id, user_id, name, email, role)
  VALUES (v_new_biz_id, v_creator_staff.user_id, v_creator_staff.name, v_creator_staff.email, 'owner')
  ON CONFLICT (business_id, user_id) DO NOTHING;

  PERFORM set_config('app.avenize_staff_invite_verified', COALESCE(v_previous_staff_invite_context, ''), true);

  -- Rich subsidiary onboarding (from the 016 definition): seed the operating
  -- profile + CRM config + a default pipeline so the subsidiary is usable on
  -- day one. Each is best-effort via ON CONFLICT + undefined_table guard
  -- (tables may not exist yet if 20260818310000 hasn't been applied).
  BEGIN
    INSERT INTO public.subsidiary_profiles (business_id, display_name, description, industry, business_model)
    VALUES (v_new_biz_id, p_name, p_description, p_industry, p_business_model)
    ON CONFLICT (business_id) DO NOTHING;
  EXCEPTION WHEN undefined_table THEN NULL;
  END;

  BEGIN
    INSERT INTO public.crm_configurations (business_id)
    VALUES (v_new_biz_id)
    ON CONFLICT (business_id) DO NOTHING;
  EXCEPTION WHEN undefined_table THEN NULL;
  END;

  BEGIN
    INSERT INTO public.crm_pipeline_stages (business_id, name, key, position, probability, stage_type)
    VALUES
      (v_new_biz_id, 'Prospect', 'prospect', 0, 10.00, 'open'),
      (v_new_biz_id, 'Qualified', 'qualified', 1, 30.00, 'open'),
      (v_new_biz_id, 'Proposal', 'proposal', 2, 55.00, 'open'),
      (v_new_biz_id, 'Negotiation', 'negotiation', 3, 75.00, 'open'),
      (v_new_biz_id, 'Won', 'won', 4, 100.00, 'won'),
      (v_new_biz_id, 'Lost', 'lost', 5, 0.00, 'lost')
    ON CONFLICT (business_id, key) DO NOTHING;
  EXCEPTION WHEN undefined_table THEN NULL;
  END;

  RETURN v_new_biz_id;
END
$_function_$;

REVOKE EXECUTE ON FUNCTION public.create_subsidiary(text,text,uuid,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_subsidiary(text,text,uuid,text,text,text) TO authenticated;

-- bootstrap_business is a superseded legacy RPC; the supported onboarding
-- client calls create_business_and_owner. Disable all client execution.
REVOKE EXECUTE ON FUNCTION public.bootstrap_business(text,text,uuid) FROM PUBLIC, anon, authenticated, service_role;

-- SSO provisioning creates auth identities. It is backend-only and must never
-- be callable by browser roles. Harden its inherited search_path as well.
REVOKE EXECUTE ON FUNCTION public.provision_sso_user(uuid,text,text,text,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.provision_sso_user(uuid,text,text,text,jsonb) TO service_role;
ALTER FUNCTION public.provision_sso_user(uuid,text,text,text,jsonb)
  SET search_path TO pg_catalog, public, auth, pg_temp;

DO $verify$
DECLARE
  v_definition text;
  v_owner text;
  v_security_definer boolean;
BEGIN
  SELECT pg_get_functiondef(p.oid), pg_get_userbyid(p.proowner), p.prosecdef
    INTO v_definition, v_owner, v_security_definer
  FROM pg_proc p
  WHERE p.oid = 'public.create_business_and_owner(text,text,text,text)'::regprocedure;
  IF NOT v_security_definer OR v_owner NOT IN ('postgres','supabase_admin')
     OR position('app.avenize_staff_invite_verified' IN v_definition) = 0
     OR position('set_config' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'create_business_and_owner must be a trusted SECURITY DEFINER with scoped staff-insert context';
  END IF;

  SELECT pg_get_functiondef(p.oid), pg_get_userbyid(p.proowner), p.prosecdef
    INTO v_definition, v_owner, v_security_definer
  FROM pg_proc p
  WHERE p.oid = 'public.create_subsidiary(text,text,uuid,text,text,text)'::regprocedure;
  IF NOT v_security_definer OR v_owner NOT IN ('postgres','supabase_admin')
     OR position('app.avenize_staff_invite_verified' IN v_definition) = 0
     OR position('set_config' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'create_subsidiary must be a trusted SECURITY DEFINER with scoped staff-insert context';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.create_business_and_owner(text,text,text,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_business_and_owner(text,text,text,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.create_subsidiary(text,text,uuid,text,text,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_subsidiary(text,text,uuid,text,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Canonical onboarding/subsidiary RPC grants are not correctly scoped';
  END IF;

  IF has_function_privilege('authenticated', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Superseded bootstrap_business must not remain executable';
  END IF;

  IF has_function_privilege('authenticated', 'public.provision_sso_user(uuid,text,text,text,jsonb)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.provision_sso_user(uuid,text,text,text,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.provision_sso_user(uuid,text,text,text,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'provision_sso_user must be service_role-only';
  END IF;
END;
$verify$;

COMMIT;
