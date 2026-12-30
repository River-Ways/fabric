-- Consolidated staff identity and River Ways platform-operator boundary.
-- This final integration migration intentionally replaces the earlier staff
-- immutability trigger with one tenant-aware guard and preserves the verified
-- invitation-only SECURITY DEFINER insert context.
BEGIN;

DROP TRIGGER IF EXISTS staff_identity_scope_guard ON public.staff;
DROP TRIGGER IF EXISTS staff_role_immutability ON public.staff;
DROP FUNCTION IF EXISTS public.enforce_staff_role_immutability();

CREATE OR REPLACE FUNCTION public.guard_staff_identity_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_actor_role text;
  v_actor_business_id uuid;
BEGIN
  IF (
       auth.uid() IS NULL
       AND NULLIF(current_setting('request.jwt.claims', true), '') IS NULL
       AND current_user IN ('postgres', 'supabase_admin')
     )
     OR current_user = 'service_role'
     OR auth.jwt()->>'role' = 'service_role'
     OR (
       TG_OP = 'INSERT'
       AND current_user IN ('postgres', 'supabase_admin')
       AND current_setting('app.avenize_staff_invite_verified', true) = 'true'
       AND pg_trigger_depth() = 1
     ) THEN
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
  END IF;

  SELECT actor.role, actor.business_id
    INTO v_actor_role, v_actor_business_id
  FROM public.get_current_staff() AS actor
  LIMIT 1;

  IF v_actor_role IS NULL OR v_actor_business_id IS NULL THEN
    RAISE EXCEPTION 'A verified business staff identity is required for staff mutations'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.business_id IS DISTINCT FROM v_actor_business_id THEN
      RAISE EXCEPTION 'Staff cannot be created outside the actor business' USING ERRCODE = '42501';
    END IF;
    IF v_actor_role = 'manager' THEN
      IF NEW.role IN ('owner', 'admin', 'manager')
         OR NEW.member_kind IN ('owner', 'admin')
         OR NEW.active_role IN ('owner', 'admin', 'manager') THEN
        RAISE EXCEPTION 'Managers cannot create elevated administrative or manager staff' USING ERRCODE = '42501';
      END IF;
    ELSIF v_actor_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'Only business owners, admins, or managers can create staff' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    IF OLD.business_id IS DISTINCT FROM v_actor_business_id
       OR NEW.business_id IS DISTINCT FROM OLD.business_id THEN
      RAISE EXCEPTION 'Staff cannot change tenant association or update staff outside their business'
        USING ERRCODE = '42501';
    END IF;

    IF v_actor_role IN ('owner', 'admin') THEN
      RETURN NEW;
    ELSIF v_actor_role = 'manager' THEN
      IF (to_jsonb(NEW) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'department', 'job_title',
            'bio', 'hobbies', 'location', 'pronouns', 'emergency_contact',
            'updated_at'
          ]::text[])
         IS DISTINCT FROM
         (to_jsonb(OLD) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'department', 'job_title',
            'bio', 'hobbies', 'location', 'pronouns', 'emergency_contact',
            'updated_at'
          ]::text[]) THEN
        RAISE EXCEPTION 'Managers cannot change staff identity, role, membership, or activation state'
          USING ERRCODE = '42501';
      END IF;
      RETURN NEW;
    ELSE
      IF OLD.user_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Staff may update only their own profile' USING ERRCODE = '42501';
      END IF;
      IF (to_jsonb(NEW) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'bio', 'hobbies',
            'location', 'pronouns', 'emergency_contact', 'updated_at'
          ]::text[])
         IS DISTINCT FROM
         (to_jsonb(OLD) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'bio', 'hobbies',
            'location', 'pronouns', 'emergency_contact', 'updated_at'
          ]::text[]) THEN
        RAISE EXCEPTION 'Staff may update profile fields only; role and tenant identity are protected'
          USING ERRCODE = '42501';
      END IF;
      RETURN NEW;
    END IF;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.business_id IS DISTINCT FROM v_actor_business_id THEN
      RAISE EXCEPTION 'Staff cannot be deleted outside the actor business' USING ERRCODE = '42501';
    END IF;
    IF v_actor_role IN ('owner', 'admin') THEN RETURN OLD; END IF;
    IF v_actor_role = 'manager'
       AND OLD.role NOT IN ('owner', 'admin')
       AND OLD.member_kind NOT IN ('owner', 'admin') THEN
      RETURN OLD;
    END IF;
    RAISE EXCEPTION 'This role cannot delete the selected staff record' USING ERRCODE = '42501';
  END IF;
  RETURN NULL;
END;
$function$;

DROP TRIGGER IF EXISTS staff_identity_scope_guard ON public.staff;
CREATE TRIGGER staff_identity_scope_guard
BEFORE INSERT OR UPDATE OR DELETE ON public.staff
FOR EACH ROW EXECUTE FUNCTION public.guard_staff_identity_scope();


-- Keep invite creation and acceptance authorization symmetric: managers may
-- invite operational staff, but only owners/admins may issue admin invitations.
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
SET search_path TO public, pg_temp
AS $create_invite$
DECLARE
  v_business_id uuid;
  v_inviter public.staff%ROWTYPE;
  v_seat_ok boolean;
  v_token text;
  v_role text;
  v_kind text;
  v_days integer;
  v_active_staff_count integer;
BEGIN
  SELECT count(*) INTO v_active_staff_count FROM public.get_current_staff();
  IF p_business_id IS NULL AND v_active_staff_count > 1 THEN
    RAISE EXCEPTION 'Business id must be specified when the caller belongs to multiple businesses.'
      USING ERRCODE='22023';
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
    RAISE EXCEPTION 'Only active business members can send invites.' USING ERRCODE='42501';
  END IF;

  v_business_id := COALESCE(p_business_id, v_inviter.business_id);
  v_role := lower(btrim(p_role));
  v_kind := lower(btrim(p_member_kind));
  v_days := LEAST(GREATEST(COALESCE(p_expires_days, 7), 1), 30);
  IF v_inviter.business_id IS DISTINCT FROM v_business_id
     OR v_inviter.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized to invite to this business.' USING ERRCODE='42501';
  END IF;
  IF p_email IS NULL OR btrim(p_email) = '' THEN
    RAISE EXCEPTION 'Invitee email is required' USING ERRCODE='23502';
  END IF;
  IF v_role IS NULL OR v_role NOT IN ('admin','manager','team_lead','staff') THEN
    RAISE EXCEPTION 'Invalid or non-invitable staff role.' USING ERRCODE='23514';
  END IF;
  IF v_role IN ('admin', 'manager') AND v_inviter.role NOT IN ('owner','admin') THEN
    RAISE EXCEPTION 'Only an owner or admin may issue an admin or manager invitation.' USING ERRCODE='42501';
  END IF;
  IF v_kind IS NULL OR v_kind NOT IN ('staff','consultant','vendor','expert','partner') THEN
    RAISE EXCEPTION 'Invalid or non-invitable member kind.' USING ERRCODE='23514';
  END IF;

  SELECT public.can_add_team_member(v_business_id) INTO v_seat_ok;
  IF v_seat_ok IS NOT TRUE THEN
    RETURN QUERY SELECT NULL::text, NULL::text, NULL::text, FALSE;
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.invites i
     WHERE i.business_id = v_business_id
       AND i.email = lower(btrim(p_email))
       AND i.used = FALSE
       AND (i.expires_at IS NULL OR i.expires_at > now())
  ) THEN
    RAISE EXCEPTION 'A pending invite already exists for this email.' USING ERRCODE='23505';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');
  INSERT INTO public.invites (business_id,email,role,member_kind,token,created_by,expires_at)
  VALUES (
    v_business_id, lower(btrim(p_email)), v_role, v_kind, v_token, v_inviter.id,
    now() + (v_days || ' days')::interval
  );

  RETURN QUERY SELECT v_token, '/join/' || v_token,
    (SELECT b.name FROM public.businesses b WHERE b.id = v_business_id), TRUE;
END;
$create_invite$;

REVOKE EXECUTE ON FUNCTION public.create_invite(text,text,text,uuid,integer) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.create_invite(text,text,text,uuid,integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.accept_invite(p_token text, p_staff_name text DEFAULT NULL)
RETURNS TABLE(p_business_id uuid, p_staff_id uuid, p_role text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public, extensions, auth, storage, pg_temp AS $function$
DECLARE v_invite RECORD; v_staff_id uuid; v_user_email text; v_staff_name text; v_previous_staff_invite_context text; v_seat_ok boolean; v_inviter_role text;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN RAISE EXCEPTION 'Invalid or expired invite'; END IF;
  SELECT * INTO v_invite FROM public.invites i WHERE i.token=btrim(p_token) AND i.used=false AND (i.expires_at IS NULL OR i.expires_at>now()) FOR UPDATE;
  IF v_invite IS NULL THEN RAISE EXCEPTION 'Invalid or expired invite'; END IF;
  SELECT u.email INTO v_user_email FROM auth.users u WHERE u.id=auth.uid();
  IF lower(btrim(v_invite.email)) IS DISTINCT FROM lower(btrim(v_user_email)) THEN RAISE EXCEPTION 'Email mismatch - use the invited email address'; END IF;
  IF EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid() AND s.business_id=v_invite.business_id) THEN RAISE EXCEPTION 'Already a member of this business'; END IF;
  IF v_invite.role IS NULL OR v_invite.role NOT IN ('admin','manager','team_lead','staff') THEN
    RAISE EXCEPTION 'Invite contains an invalid or non-invitable staff role.' USING ERRCODE='23514';
  END IF;
  IF v_invite.member_kind IS NULL OR v_invite.member_kind NOT IN ('staff','consultant','vendor','expert','partner') THEN
    RAISE EXCEPTION 'Invite contains an invalid or non-invitable member kind.' USING ERRCODE='23514';
  END IF;
  IF v_invite.role IN ('admin', 'manager') THEN
    -- Revalidate authority at redemption, not only at invite creation. This
    -- also closes pending manager invitations created before the final-order
    -- create_invite guard was installed.
    SELECT s.role INTO v_inviter_role
      FROM public.staff s
     WHERE s.id = v_invite.created_by
       AND s.business_id = v_invite.business_id
       AND COALESCE(s.is_active, true)
       AND COALESCE(s.active, true);
    IF v_inviter_role IS DISTINCT FROM 'owner' AND v_inviter_role IS DISTINCT FROM 'admin' THEN
      RAISE EXCEPTION 'Only an active owner or admin may issue an admin or manager invitation.' USING ERRCODE='42501';
    END IF;
  END IF;
  -- Serialize acceptance per business so concurrent invite redemptions cannot
  -- both pass the seat check against the same remaining seat.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_invite.business_id::text, 0));
  SELECT public.can_add_team_member(v_invite.business_id) INTO v_seat_ok;
  IF v_seat_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'Seat limit reached for this plan. Ask an admin to upgrade or remove a seat.'
      USING ERRCODE='55006';
  END IF;
  v_staff_name:=COALESCE(NULLIF(trim(p_staff_name),''),(SELECT raw_user_meta_data->>'full_name' FROM auth.users WHERE id=auth.uid()),'Team member');
  v_previous_staff_invite_context := current_setting('app.avenize_staff_invite_verified', true);
  PERFORM set_config('app.avenize_staff_invite_verified', 'true', true);
  INSERT INTO public.staff(business_id,user_id,name,full_name,email,role,member_kind,onboarding_completed) VALUES(v_invite.business_id,auth.uid(),v_staff_name,v_staff_name,v_invite.email,CASE WHEN v_invite.role IN ('owner','admin','manager','team_lead','staff') THEN v_invite.role ELSE 'staff' END,CASE WHEN v_invite.member_kind IN ('staff','consultant','vendor','expert','partner') THEN v_invite.member_kind ELSE 'staff' END,false) RETURNING id INTO v_staff_id;
  PERFORM set_config('app.avenize_staff_invite_verified', COALESCE(v_previous_staff_invite_context, ''), true);
  UPDATE public.invites SET used=true,used_at=now() WHERE id=v_invite.id AND used=false;
  IF NOT FOUND THEN RAISE EXCEPTION 'Invite was already accepted'; END IF;
  RETURN QUERY SELECT v_invite.business_id,v_staff_id,v_invite.role;
END; $function$;

-- Invitation redemption is an authenticated-user operation only. Do not
-- leave PostgreSQL's default PUBLIC EXECUTE grant on this SECURITY DEFINER RPC.
REVOKE EXECUTE ON FUNCTION public.accept_invite(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_invite(text, text) TO authenticated;

DO $verify$
DECLARE
  v_guard text;
  v_accept text;
  v_accept_owner text;
  v_accept_security_definer boolean;
BEGIN
  SELECT pg_get_functiondef('public.guard_staff_identity_scope()'::regprocedure)
    INTO v_guard;
  SELECT pg_get_functiondef(p.oid), r.rolname, p.prosecdef
    INTO v_accept, v_accept_owner, v_accept_security_definer
  FROM pg_proc p
  JOIN pg_roles r ON r.oid = p.proowner
  WHERE p.oid = 'public.accept_invite(text,text)'::regprocedure;

  IF position('app.avenize_staff_invite_verified' IN v_guard) = 0
     OR position('request.jwt.claims' IN v_guard) = 0
     OR position('NULLIF' IN v_guard) = 0
     OR position('auth.jwt()' IN v_guard) = 0
     OR position('TG_OP = ''INSERT''' IN v_guard) = 0
     OR position('pg_trigger_depth() = 1' IN v_guard) = 0 THEN
    RAISE EXCEPTION 'Staff identity guard is missing the invite-only trusted insert context';
  END IF;
  IF NOT v_accept_security_definer OR v_accept_owner NOT IN ('postgres', 'supabase_admin') THEN
    RAISE EXCEPTION 'accept_invite must remain SECURITY DEFINER owned by postgres or supabase_admin';
  END IF;
  IF position('app.avenize_staff_invite_verified' IN v_accept) = 0
     OR position('set_config' IN v_accept) = 0 THEN
    RAISE EXCEPTION 'accept_invite is missing the scoped trusted insert context';
  END IF;
END;
$verify$;

-- Canonical platform-operator authority: the protected user-ID roster.
-- The older public.riverways_admins email allowlist is legacy compatibility
-- data only and must never grant platform access. MFA-required roster members
-- must present an AAL2 JWT before either platform-admin helper returns true.
CREATE OR REPLACE FUNCTION public.is_riverways_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
      FROM platform.riverways_admins AS roster
     WHERE roster.user_id = auth.uid()
       AND roster.active IS TRUE
       AND (
         roster.mfa_required IS FALSE
         OR auth.jwt()->>'aal' = 'aal2'
       )
  );
$function$;

REVOKE EXECUTE ON FUNCTION public.is_riverways_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin() TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT COALESCE(public.is_riverways_admin(), false);
$function$;

REVOKE EXECUTE ON FUNCTION public.is_platform_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated, service_role;

-- platform_admins is a legacy compatibility table only. No API role may
-- inspect or mutate the allowlist; the service role provisions it if needed.
-- All platform-operator authorization is resolved by is_riverways_admin().
-- Keep RLS enabled without FORCE: postgres owns this legacy table and needs migration-time maintenance.
-- API roles have no grants or policies; service_role bypasses RLS for controlled provisioning.
ALTER TABLE public.platform_admins ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS platform_admins_read ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_write ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_select ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_insert ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_update ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_delete ON public.platform_admins;

REVOKE ALL ON TABLE public.platform_admins FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.platform_admins TO service_role;

COMMENT ON TABLE public.platform_admins IS
  'Legacy compatibility table only. Platform operator authorization is sourced exclusively from the active River Ways roster via public.is_riverways_admin(). Service-role managed; no client access.';

COMMIT;
