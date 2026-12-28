-- Final-order invitation authorization closure.
--
-- The z_rpc_role_authorization_closure migration redefines create_invite after
-- timestamped migrations and omitted the manager-specific elevated-role rule.
-- This additive migration sorts after the existing z-prefixed closures and
-- reasserts the canonical invitation authorization boundary.
--
-- Managers may invite team_lead/staff; only owners/admins may issue admin or
-- manager invitations. Acceptance separately rechecks inviter authority,
-- invitation validity and seat availability under a per-business lock.

BEGIN;

-- Distinguish a true no-JWT server context from an anonymous browser JWT.
-- A role-only JWT (role=anon) has no sub, but is still a browser request and
-- must never inherit the internal no-JWT bypass.
CREATE OR REPLACE FUNCTION public.is_business_member(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
AS $function$
  SELECT (
    COALESCE(auth.jwt()->>'role', '') = 'service_role'
    OR (
      NULLIF(current_setting('request.jwt.claims', true), '') IS NULL
      AND current_user IN ('postgres', 'supabase_admin', 'service_role')
    )
  )
  OR EXISTS (
    SELECT 1
      FROM public.get_current_accessible_businesses() ab
     WHERE ab.business_id = p_business_id
  );
$function$;

CREATE OR REPLACE FUNCTION public.has_business_role(p_business_id uuid, p_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
AS $function$
  SELECT (
    COALESCE(auth.jwt()->>'role', '') = 'service_role'
    OR (
      NULLIF(current_setting('request.jwt.claims', true), '') IS NULL
      AND current_user IN ('postgres', 'supabase_admin', 'service_role')
    )
  )
  OR EXISTS (
    SELECT 1
      FROM public.get_current_staff() cs
     WHERE cs.business_id = p_business_id
       AND cs.role = ANY(p_roles)
  );
$function$;

-- The guard reads request-scoped identity, which may change between
-- statements inside a transaction (for example, a webhook/test harness). It
-- must be VOLATILE so PostgreSQL never reuses an earlier internal-context
-- decision for a later browser caller in the same transaction.
CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = public, extensions, auth, storage, pg_temp
AS $assert_business_access$
BEGIN
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
END;
$assert_business_access$;

REVOKE EXECUTE ON FUNCTION public.assert_business_access(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assert_business_access(uuid) TO authenticated, service_role;

-- The context graph writer follows the same caller classification. It allows
-- true no-JWT internal jobs and service_role, but never treats a role-only
-- anonymous JWT as an internal caller.
CREATE OR REPLACE FUNCTION public.link_entities(
  p_business_id uuid,
  p_source_type text,
  p_source_id uuid,
  p_relationship text,
  p_target_type text,
  p_target_id uuid,
  p_origin text DEFAULT 'derived',
  p_confidence numeric DEFAULT NULL,
  p_metadata jsonb DEFAULT '{}'::jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $link_entities$
DECLARE
  v_claims text;
  v_role text;
  v_is_internal boolean;
BEGIN
  v_claims := NULLIF(current_setting('request.jwt.claims', true), '');
  v_role := COALESCE(auth.jwt()->>'role', '');
  v_is_internal := v_role = 'service_role'
    OR (v_claims IS NULL AND session_user IN ('postgres', 'supabase_admin'));

  IF NOT v_is_internal THEN
    -- Do not use get_current_staff() here: its no-JWT internal behavior is
    -- intentionally broader than browser membership and must not authorize
    -- an anonymous role-only JWT.
    IF auth.uid() IS NULL OR NOT EXISTS (
      SELECT 1
        FROM public.staff s
       WHERE s.user_id = auth.uid()
         AND s.business_id = p_business_id
         AND COALESCE(s.is_active, s.active, true)
    ) THEN
      RETURN;
    END IF;
  END IF;

  INSERT INTO public.entity_relationships (
    business_id, source_type, source_id,
    relationship, target_type, target_id,
    origin, confidence, metadata
  )
  VALUES (
    p_business_id, p_source_type, p_source_id,
    p_relationship, p_target_type, p_target_id,
    p_origin, p_confidence, p_metadata
  )
  ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
  DO UPDATE SET
    metadata = EXCLUDED.metadata,
    confidence = COALESCE(EXCLUDED.confidence, entity_relationships.confidence);
END;
$link_entities$;

REVOKE ALL ON FUNCTION public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb) FROM PUBLIC, anon;

CREATE OR REPLACE FUNCTION public.create_invite(
  p_email text,
  p_role text DEFAULT 'staff',
  p_member_kind text DEFAULT 'staff',
  p_business_id uuid DEFAULT NULL,
  p_expires_days integer DEFAULT 7
)
RETURNS TABLE(p_token text, p_join_url text, p_business_name text, p_seat_available boolean)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
  v_inviter public.staff%ROWTYPE;
  v_seat_ok boolean;
  v_token text;
  v_role text := lower(btrim(p_role));
  v_kind text := lower(btrim(p_member_kind));
  v_days integer;
BEGIN
  SELECT * INTO v_inviter
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND COALESCE(s.is_active, s.active, true)
   LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only active business members can send invites.'
      USING ERRCODE='42501';
  END IF;

  v_business_id := COALESCE(p_business_id, v_inviter.business_id);
  IF v_inviter.business_id IS DISTINCT FROM v_business_id
     OR v_inviter.role NOT IN ('owner','admin','manager')
     OR NOT public.has_business_role(v_business_id, ARRAY['owner','admin','manager']) THEN
    RAISE EXCEPTION 'Not authorized to invite to this business.'
      USING ERRCODE='42501';
  END IF;

  IF p_email IS NULL OR btrim(p_email) = '' THEN
    RAISE EXCEPTION 'Invitee email is required' USING ERRCODE='23502';
  END IF;
  IF v_role IS NULL OR v_role NOT IN ('admin','manager','team_lead','staff') THEN
    RAISE EXCEPTION 'Invalid or non-invitable staff role.' USING ERRCODE='23514';
  END IF;
  IF v_kind IS NULL OR v_kind NOT IN ('staff','consultant','vendor','expert','partner') THEN
    RAISE EXCEPTION 'Invalid or non-invitable member kind.' USING ERRCODE='23514';
  END IF;

  IF v_inviter.role = 'manager' AND v_role IN ('admin','manager') THEN
    RAISE EXCEPTION 'Managers cannot grant elevated administrative roles.'
      USING ERRCODE='42501';
  END IF;
  IF v_inviter.role = 'admin' AND v_role = 'owner' THEN
    RAISE EXCEPTION 'Owner role cannot be granted by invitation.' USING ERRCODE='42501';
  END IF;

  v_days := LEAST(GREATEST(COALESCE(p_expires_days, 7), 1), 30);
  SELECT public.can_add_team_member(v_business_id) INTO v_seat_ok;
  IF v_seat_ok IS NOT TRUE THEN
    RETURN QUERY SELECT NULL::text, NULL::text, NULL::text, FALSE;
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.invites i
     WHERE i.business_id = v_business_id
       AND i.email = lower(btrim(p_email))
       AND i.used = false
       AND (i.expires_at IS NULL OR i.expires_at > now())
  ) THEN
    RAISE EXCEPTION 'A pending invite already exists for this email.' USING ERRCODE='23505';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');
  INSERT INTO public.invites(business_id,email,role,member_kind,token,created_by,expires_at)
  VALUES(v_business_id,lower(btrim(p_email)),v_role,v_kind,v_token,v_inviter.id,
         now() + (v_days || ' days')::interval);

  RETURN QUERY
    SELECT v_token, '/join/' || v_token,
           (SELECT b.name FROM public.businesses b WHERE b.id = v_business_id), TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_invite(text,text,text,uuid,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_invite(text,text,text,uuid,integer) TO authenticated;

DO $verify$
DECLARE
  v_definition text;
  v_member_definition text;
  v_role_definition text;
  v_link_definition text;
  v_assert_volatility "char";
BEGIN
  SELECT pg_get_functiondef('public.create_invite(text,text,text,uuid,integer)'::regprocedure)
    INTO v_definition;
  SELECT pg_get_functiondef('public.is_business_member(uuid)'::regprocedure)
    INTO v_member_definition;
  SELECT pg_get_functiondef('public.has_business_role(uuid,text[])'::regprocedure)
    INTO v_role_definition;
  SELECT pg_get_functiondef('public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure)
    INTO v_link_definition;
  SELECT p.provolatile
    INTO v_assert_volatility
    FROM pg_proc p
   WHERE p.oid = 'public.assert_business_access(uuid)'::regprocedure;

  IF position('Managers cannot grant elevated administrative roles.' IN v_definition) = 0
     OR position('can_add_team_member' IN v_definition) = 0
     OR position('has_business_role' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Final create_invite definition is missing authorization or seat gates';
  END IF;
  IF position('auth.jwt()' IN v_member_definition) = 0
     OR position('request.jwt.claims' IN v_member_definition) = 0
     OR position('current_user' IN v_member_definition) = 0
     OR position('auth.jwt()' IN v_role_definition) = 0
     OR position('current_user' IN v_role_definition) = 0 THEN
    RAISE EXCEPTION 'Business authorization helpers are missing the no-JWT/service-role distinction';
  END IF;
  IF position('v_is_internal' IN v_link_definition) = 0
     OR position('auth.jwt()' IN v_link_definition) = 0
     OR position('request.jwt.claims' IN v_link_definition) = 0
     OR position('session_user' IN v_link_definition) = 0
     OR position('auth.uid() IS NULL' IN v_link_definition) = 0
     OR position('public.staff' IN v_link_definition) = 0 THEN
    RAISE EXCEPTION 'link_entities is missing the safe internal caller classification';
  END IF;
  IF v_assert_volatility <> 'v' THEN
    RAISE EXCEPTION 'assert_business_access must be VOLATILE to avoid stale JWT decisions';
  END IF;
END;
$verify$;

COMMIT;
