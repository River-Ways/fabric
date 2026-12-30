-- Forward-only correction: preserve canonical owner bootstrap and invite
-- acceptance without trusting caller-settable custom GUCs as authorization.
--
-- The earlier staff identity guard required an existing staff actor for every
-- INSERT. That blocked create_business_and_owner for a first-time founder.
-- Its invite exception relied on a custom GUC, which any SQL caller can set.
-- This closure proves each trusted insert from canonical database state.

BEGIN;

-- Private transaction-scoped proof. Only trusted SECURITY DEFINER owners may
-- write/read/delete it; API roles have no table privileges or RLS policies.
CREATE TABLE IF NOT EXISTS public.staff_invite_insert_proofs (
  transaction_id bigint NOT NULL,
  invite_id uuid NOT NULL,
  user_id uuid NOT NULL,
  business_id uuid NOT NULL,
  role text NOT NULL,
  member_kind text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  -- One redemption proof per transaction: no second invite can reuse or
  -- race the same trigger authorization context.
  PRIMARY KEY (transaction_id)
);
ALTER TABLE public.staff_invite_insert_proofs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.staff_invite_insert_proofs FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT, INSERT, DELETE ON TABLE public.staff_invite_insert_proofs TO postgres;
DO $grant_supabase_admin$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'supabase_admin') THEN
    EXECUTE 'GRANT SELECT, INSERT, DELETE ON TABLE public.staff_invite_insert_proofs TO supabase_admin';
  END IF;
END;
$grant_supabase_admin$;

CREATE OR REPLACE FUNCTION public.guard_staff_identity_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_actor_role text;
  v_actor_business_id uuid;
  v_proof_invite_id uuid;
BEGIN
  -- First-time owner bootstrap: permit only the authenticated user whose
  -- group-owner membership and organization were created in this transaction,
  -- and only for their own owner/member_kind=owner staff identity.
  IF TG_OP = 'INSERT'
     AND current_user IN ('postgres', 'supabase_admin')
     AND auth.uid() IS NOT NULL
     AND NEW.user_id IS NOT DISTINCT FROM auth.uid()
     AND NEW.role = 'owner'
     AND NEW.member_kind = 'owner'
     AND EXISTS (
       SELECT 1
         FROM public.businesses b
         JOIN public.organizations o
           ON o.id = b.organization_id
         JOIN public.organization_memberships om
           ON om.organization_id = o.id
        WHERE b.id = NEW.business_id
          AND om.user_id = auth.uid()
          AND om.role = 'group_owner'
          AND om.is_active IS TRUE
          AND o.created_at = transaction_timestamp()
          AND om.created_at = transaction_timestamp()
     ) THEN
    RETURN NEW;
  END IF;

  -- Invitation acceptance: require a single-use proof row created by the
  -- canonical accept_invite SECURITY DEFINER function in this transaction.
  -- The proof identifies the exact locked invite and is consumed here.
  IF TG_OP = 'INSERT'
     AND current_user IN ('postgres', 'supabase_admin')
     AND auth.uid() IS NOT NULL
     AND NEW.user_id IS NOT DISTINCT FROM auth.uid() THEN
    SELECT proof.invite_id
      INTO v_proof_invite_id
      FROM public.staff_invite_insert_proofs proof
      JOIN public.invites i ON i.id = proof.invite_id
      JOIN auth.users invited_user ON invited_user.id = auth.uid()
      JOIN public.staff inviter
        ON inviter.id = i.created_by
       AND inviter.business_id = i.business_id
     WHERE proof.transaction_id = txid_current()
       AND proof.user_id = auth.uid()
       AND proof.business_id = NEW.business_id
       AND proof.role = NEW.role
       AND proof.member_kind = NEW.member_kind
       AND i.business_id = NEW.business_id
       AND lower(btrim(i.email)) = lower(btrim(invited_user.email))
       AND i.used IS FALSE
       AND (i.expires_at IS NULL OR i.expires_at > now())
       AND i.role = NEW.role
       AND i.member_kind = NEW.member_kind
       AND COALESCE(inviter.is_active, inviter.active, true) IS TRUE
       AND inviter.role IN ('owner', 'admin', 'manager')
       AND (i.role NOT IN ('owner', 'admin', 'manager') OR inviter.role IN ('owner', 'admin'))
       AND public.can_add_team_member(i.business_id) IS TRUE
     LIMIT 1;

    IF v_proof_invite_id IS NOT NULL THEN
      DELETE FROM public.staff_invite_insert_proofs
       WHERE transaction_id = txid_current()
         AND invite_id = v_proof_invite_id
         AND user_id = auth.uid()
         AND business_id = NEW.business_id
         AND role = NEW.role
         AND member_kind = NEW.member_kind;
      IF FOUND THEN
        RETURN NEW;
      END IF;
    END IF;
  END IF;

  -- Trusted SQL maintenance and direct service_role statements remain available.
  -- SECURITY DEFINER RPCs do not inherit this bypass: they must pass the
  -- verified staff-actor checks below or the canonical invite-proof path above.
  IF current_user IN ('postgres', 'supabase_admin')
     OR current_user = 'service_role' THEN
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
      RAISE EXCEPTION 'Staff cannot be created outside the actor business'
        USING ERRCODE = '42501';
    END IF;

    IF v_actor_role = 'manager' THEN
      IF NEW.role IN ('owner', 'admin', 'manager')
         OR NEW.member_kind IN ('owner', 'admin')
         OR NEW.active_role IN ('owner', 'admin', 'manager') THEN
        RAISE EXCEPTION 'Managers cannot create elevated administrative or manager staff'
          USING ERRCODE = '42501';
      END IF;
    ELSIF v_actor_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'Only business owners, admins, or managers can create staff'
        USING ERRCODE = '42501';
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
        RAISE EXCEPTION 'Staff may update only their own profile'
          USING ERRCODE = '42501';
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
      RAISE EXCEPTION 'Staff cannot be deleted outside the actor business'
        USING ERRCODE = '42501';
    END IF;
    IF v_actor_role IN ('owner', 'admin') THEN
      RETURN OLD;
    END IF;
    IF v_actor_role = 'manager'
       AND OLD.role NOT IN ('owner', 'admin')
       AND OLD.member_kind NOT IN ('owner', 'admin') THEN
      RETURN OLD;
    END IF;
    RAISE EXCEPTION 'This role cannot delete the selected staff record'
      USING ERRCODE = '42501';
  END IF;

  RETURN NULL;
END;
$function$;

-- Remove the caller-settable GUC from invite redemption. The trigger now
-- validates the pending invite, invitee email, inviter authority and seat.
CREATE OR REPLACE FUNCTION public.accept_invite(
  p_token text,
  p_staff_name text DEFAULT NULL
)
RETURNS TABLE(p_business_id uuid, p_staff_id uuid, p_role text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_invite RECORD;
  v_staff_id uuid;
  v_user_email text;
  v_staff_name text;
  v_seat_ok boolean;
  v_inviter_role text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT * INTO v_invite
    FROM public.invites i
   WHERE i.token = btrim(p_token)
     AND i.used = false
     AND (i.expires_at IS NULL OR i.expires_at > now())
   FOR UPDATE;

  IF v_invite IS NULL THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT u.email INTO v_user_email
    FROM auth.users u
   WHERE u.id = auth.uid();

  IF lower(btrim(v_invite.email)) IS DISTINCT FROM lower(btrim(v_user_email)) THEN
    RAISE EXCEPTION 'Email mismatch - use the invited email address';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND s.business_id = v_invite.business_id
  ) THEN
    RAISE EXCEPTION 'Already a member of this business';
  END IF;

  IF v_invite.role IS NULL
     OR v_invite.role NOT IN ('admin', 'manager', 'team_lead', 'staff') THEN
    RAISE EXCEPTION 'Invite contains an invalid or non-invitable staff role.'
      USING ERRCODE = '23514';
  END IF;
  IF v_invite.member_kind IS NULL
     OR v_invite.member_kind NOT IN ('staff', 'consultant', 'vendor', 'expert', 'partner') THEN
    RAISE EXCEPTION 'Invite contains an invalid or non-invitable member kind.'
      USING ERRCODE = '23514';
  END IF;

  -- Lock the inviter through commit so a concurrent demotion/deactivation
  -- cannot race the authorization check and the staff-row insert. The trigger
  -- rechecks this same row; this lock makes that decision stable for the
  -- lifetime of the redemption transaction.
  SELECT s.role INTO v_inviter_role
    FROM public.staff s
   WHERE s.id = v_invite.created_by
     AND s.business_id = v_invite.business_id
     AND COALESCE(s.is_active, s.active, true)
   FOR SHARE;

  IF v_inviter_role IS NULL
     OR v_inviter_role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an active owner, admin, or manager may issue an invitation.'
      USING ERRCODE = '42501';
  END IF;

  IF v_invite.role IN ('admin', 'manager')
     AND v_inviter_role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only an active owner or admin may issue an admin or manager invitation.'
      USING ERRCODE = '42501';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(v_invite.business_id::text, 0));
  SELECT public.can_add_team_member(v_invite.business_id) INTO v_seat_ok;
  IF v_seat_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'Seat limit reached for this plan. Ask an admin to upgrade or remove a seat.'
      USING ERRCODE = '55006';
  END IF;

  v_staff_name := COALESCE(
    NULLIF(trim(p_staff_name), ''),
    (SELECT raw_user_meta_data->>'full_name'
       FROM auth.users WHERE id = auth.uid()),
    'Team member'
  );

  -- Bind the privileged staff insert to this exact, locked invite and actor.
  -- The trigger consumes this proof before allowing the row to be inserted.
  INSERT INTO public.staff_invite_insert_proofs (
    transaction_id, invite_id, user_id, business_id, role, member_kind
  ) VALUES (
    txid_current(), v_invite.id, auth.uid(), v_invite.business_id,
    v_invite.role, v_invite.member_kind
  );

  INSERT INTO public.staff (
    business_id, user_id, name, full_name, email, role, member_kind, onboarding_completed
  )
  VALUES (
    v_invite.business_id,
    auth.uid(),
    v_staff_name,
    v_staff_name,
    v_invite.email,
    v_invite.role,
    v_invite.member_kind,
    false
  )
  RETURNING id INTO v_staff_id;

  IF EXISTS (
    SELECT 1 FROM public.staff_invite_insert_proofs
     WHERE transaction_id = txid_current()
       AND invite_id = v_invite.id
  ) THEN
    RAISE EXCEPTION 'Staff invite insert proof was not consumed by the identity guard'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.invites
     SET used = true, used_at = now()
   WHERE id = v_invite.id
     AND used = false;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invite was already accepted';
  END IF;

  RETURN QUERY SELECT v_invite.business_id, v_staff_id, v_invite.role;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.accept_invite(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_invite(text, text) TO authenticated;

-- Keep the legacy RPC signature safe for older clients, but route it through
-- the one canonical onboarding transaction. Do not duplicate staff INSERT
-- authority in a second SECURITY DEFINER implementation.
CREATE OR REPLACE FUNCTION public.bootstrap_business(
  p_business_name text,
  p_staff_full_name text,
  p_user_id uuid DEFAULT auth.uid()
) RETURNS TABLE(business_id uuid, user_id uuid, staff_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
BEGIN
  IF v_user_id IS NULL OR p_user_id IS DISTINCT FROM v_user_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT created.p_business_id, v_user_id, created.p_staff_id
    FROM public.create_business_and_owner(
      p_business_name,
      NULL,
      p_staff_full_name,
      'Owner'
    ) AS created;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.bootstrap_business(text, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.bootstrap_business(text, text, uuid) TO authenticated;

DO $verify$
DECLARE
  v_guard text;
  v_accept text;
  v_bootstrap text;
BEGIN
  SELECT pg_get_functiondef('public.guard_staff_identity_scope()'::regprocedure)
    INTO v_guard;
  SELECT pg_get_functiondef('public.accept_invite(text,text)'::regprocedure)
    INTO v_accept;
  SELECT pg_get_functiondef('public.bootstrap_business(text,text,uuid)'::regprocedure)
    INTO v_bootstrap;

  IF position('create_business_and_owner' IN v_bootstrap) = 0
     OR position('INSERT INTO public.staff' IN v_bootstrap) > 0
     OR position('p_user_id IS DISTINCT FROM v_user_id' IN v_bootstrap) = 0
     OR has_function_privilege('anon', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Legacy bootstrap RPC must delegate to canonical authenticated onboarding and deny anonymous execution';
  END IF;

  IF position('organization_memberships' IN v_guard) = 0
     OR position('group_owner' IN v_guard) = 0
     OR position('staff_invite_insert_proofs' IN v_guard) = 0
     OR position('transaction_id' IN v_guard) = 0
     OR position('can_add_team_member' IN v_guard) = 0 THEN
    RAISE EXCEPTION 'Staff guard is missing canonical owner bootstrap or invite proof';
  END IF;
  IF position('app.avenize_staff_invite_verified' IN v_guard) > 0
     OR position('auth.jwt()' IN v_guard) > 0
     OR position('current_user IN' IN v_guard) = 0
     OR position('set_config' IN v_accept) > 0
     OR position('staff_invite_insert_proofs' IN v_accept) = 0
     OR position('FOR SHARE' IN v_accept) = 0 THEN
    RAISE EXCEPTION 'Staff invite authorization must not depend on caller-settable request claims or custom GUCs';
  END IF;

  -- Keep proof issuance confined to the canonical invite RPC. An unrelated
  -- SECURITY DEFINER function must not become another proof issuer.
  IF EXISTS (
    SELECT 1
      FROM pg_catalog.pg_proc p
      JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
     WHERE p.prosecdef
       AND p.oid <> 'public.accept_invite(text,text)'::regprocedure
       AND position(
         'staff_invite_insert_proofs'
         IN pg_catalog.pg_get_functiondef(p.oid)
       ) > 0
  ) THEN
    RAISE EXCEPTION 'Only canonical accept_invite may reference the private invite proof table from SECURITY DEFINER code';
  END IF;
END;
$verify$;

COMMIT;
