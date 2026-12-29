-- Reassert the final invite RPC contract after the later role-authorization
-- closure migration. Preserve its tenant and role checks while restoring
-- case normalization, multi-business disambiguation and bounded expiry.
BEGIN;

CREATE OR REPLACE FUNCTION public.create_invite(p_email text, p_role text DEFAULT 'staff'::text, p_member_kind text DEFAULT 'staff'::text, p_business_id uuid DEFAULT NULL::uuid, p_expires_days integer DEFAULT 7)
 RETURNS TABLE(p_token text, p_join_url text, p_business_name text, p_seat_available boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO pg_catalog, public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_inviter staff%ROWTYPE;
  v_seat_ok BOOLEAN;
  v_token TEXT;
  v_role TEXT := lower(btrim(p_role));
  v_kind TEXT := lower(btrim(p_member_kind));
  v_days INTEGER;
  v_active_staff_count INTEGER;
BEGIN
  SELECT count(*) INTO v_active_staff_count FROM public.get_current_staff();
  IF p_business_id IS NULL AND v_active_staff_count > 1 THEN
    RAISE EXCEPTION 'Business id must be specified when the caller belongs to multiple businesses.'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_inviter
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true)
     AND (p_business_id IS NULL OR s.business_id = p_business_id)
   ORDER BY s.business_id
   LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only active business members can send invites.' USING ERRCODE = '42501';
  END IF;

  v_business_id := COALESCE(p_business_id, v_inviter.business_id);
  v_days := LEAST(GREATEST(COALESCE(p_expires_days, 7), 1), 30);

  IF NOT public.has_business_role(v_business_id, ARRAY['owner','admin','manager']) THEN
    RAISE EXCEPTION 'Unauthorized: owner, admin or manager role required' USING ERRCODE = '42501';
  END IF;

  IF v_inviter.business_id IS DISTINCT FROM v_business_id
     OR v_inviter.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized to invite to this business.' USING ERRCODE = '42501';
  END IF;

  IF p_email IS NULL OR btrim(p_email) = '' THEN
    RAISE EXCEPTION 'Invitee email is required' USING ERRCODE = '23502';
  END IF;

  IF v_role IS NULL OR v_role NOT IN ('admin', 'manager', 'team_lead', 'staff') THEN
    RAISE EXCEPTION 'Invalid role. Allowed: admin, manager, team_lead, staff.' USING ERRCODE = '23514';
  END IF;

  -- Managers may invite operational staff only. The role check must live in
  -- this final-order migration because it replaces earlier create_invite
  -- definitions, including the tenant-scoped staff identity migration.
  IF v_role IN ('admin', 'manager') AND v_inviter.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only an owner or admin may issue an admin or manager invitation.'
      USING ERRCODE = '42501';
  END IF;

  -- 'owner' is never invitable; other kinds are.
  IF v_kind IS NULL OR v_kind NOT IN ('staff', 'consultant', 'vendor', 'expert', 'partner') THEN
    RAISE EXCEPTION 'Invalid member kind. Allowed: staff, consultant, vendor, expert, partner.' USING ERRCODE = '23514';
  END IF;

  SELECT public.can_add_team_member(v_business_id) INTO v_seat_ok;
  IF v_seat_ok IS NOT TRUE THEN
    RETURN QUERY SELECT NULL::TEXT, NULL::TEXT, NULL::TEXT, FALSE;
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.invites
    WHERE business_id = v_business_id
      AND email = lower(btrim(p_email))
      AND used = FALSE
      AND (expires_at IS NULL OR expires_at > now())
  ) THEN
    RAISE EXCEPTION 'A pending invite already exists for this email.' USING ERRCODE = '23505';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');

  INSERT INTO public.invites (business_id, email, role, member_kind, token, created_by, expires_at)
  VALUES (v_business_id, lower(btrim(p_email)), v_role, v_kind, v_token, v_inviter.id,
          now() + (v_days || ' days')::INTERVAL);

  RETURN QUERY
    SELECT
      v_token,
      '/join/' || v_token,
      (SELECT name FROM public.businesses WHERE id = v_business_id),
      TRUE;
END
$function$;

REVOKE EXECUTE ON FUNCTION public.create_invite(text,text,text,uuid,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_invite(text,text,text,uuid,integer) TO authenticated;

DO $verify$
DECLARE
  v_definition text;
  v_owner text;
  v_security_definer boolean;
  v_config text;
BEGIN
  SELECT pg_get_functiondef(p.oid), pg_get_userbyid(p.proowner), p.prosecdef,
         array_to_string(p.proconfig, ',')
    INTO v_definition, v_owner, v_security_definer, v_config
  FROM pg_proc p
  WHERE p.oid = 'public.create_invite(text,text,text,uuid,integer)'::regprocedure;
  IF NOT v_security_definer OR v_owner NOT IN ('postgres','supabase_admin')
     OR position('lower(btrim(p_role))' IN v_definition) = 0
     OR position('lower(btrim(p_member_kind))' IN v_definition) = 0
     OR position('LEAST(GREATEST(COALESCE(p_expires_days, 7), 1), 30)' IN v_definition) = 0
     OR position('Business id must be specified when the caller belongs to multiple businesses.' IN v_definition) = 0
     OR position('search_path=pg_catalog, public, extensions, auth, storage, pg_temp' IN COALESCE(v_config, '')) = 0 THEN
    RAISE EXCEPTION 'create_invite missing normalized role/kind, bounded expiry, tenant disambiguation, or safe definer configuration';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.create_invite(text,text,text,uuid,integer)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_invite(text,text,text,uuid,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'create_invite EXECUTE grants are not authenticated-only';
  END IF;
END;
$verify$;

COMMIT;
