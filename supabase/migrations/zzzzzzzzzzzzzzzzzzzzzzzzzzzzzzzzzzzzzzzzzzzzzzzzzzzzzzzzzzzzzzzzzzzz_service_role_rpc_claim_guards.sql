-- Replace SECURITY DEFINER owner checks with explicit caller JWT-role checks.
--
-- current_user inside SECURITY DEFINER is the function owner, not the caller.
-- These service-only RPCs must authorize the request JWT role, while EXECUTE
-- remains revoked from PUBLIC, anon and authenticated.

BEGIN;

CREATE OR REPLACE FUNCTION public.claim_account_deletion_requests(p_limit INTEGER DEFAULT 25)
RETURNS TABLE (request_id UUID, user_id UUID, email TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'role'
       IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  WITH eligible AS (
    SELECT r.id
    FROM public.account_deletion_requests r
    JOIN public.staff s ON s.user_id = r.user_id
    JOIN public.businesses b ON b.id = s.business_id
    JOIN public.organization_data_retention_policies p ON p.organization_id = b.organization_id
    WHERE r.status = 'requested' AND p.processing_enabled
      AND r.requested_at + make_interval(days => p.deletion_grace_days) <= now()
      AND NOT EXISTS (
        SELECT 1 FROM public.organization_legal_holds h
        WHERE h.organization_id = b.organization_id AND h.status = 'active'
          AND (h.scope_type = 'organization'
            OR (h.scope_type = 'user' AND h.scope_id = r.user_id)
            OR (h.scope_type = 'business' AND h.scope_id = s.business_id)
            OR (h.scope_type = 'data_domain' AND h.data_domain IN ('account','identity')))
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.staff s2
        WHERE s2.business_id = s.business_id AND s2.role IN ('owner','admin')
          AND s2.user_id <> r.user_id AND COALESCE(s2.active, true) IS TRUE
      )
    ORDER BY r.requested_at
    LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 25), 100))
    FOR UPDATE OF r SKIP LOCKED
  ), claimed AS (
    UPDATE public.account_deletion_requests r
    SET status='in_review', resolution_note='Claimed by privacy deletion processor after retention and legal-hold checks.'
    FROM eligible e WHERE r.id=e.id
    RETURNING r.id,r.user_id,r.email
  ) SELECT c.id,c.user_id,c.email FROM claimed c;
END; $$;

CREATE OR REPLACE FUNCTION public.finalize_account_deletion(p_request_id UUID,p_success BOOLEAN,p_note TEXT DEFAULT NULL)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'role'
       IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;
  UPDATE public.account_deletion_requests
  SET status=CASE WHEN p_success THEN 'completed' ELSE 'requested' END,
      processed_at=CASE WHEN p_success THEN now() ELSE NULL END,
      resolution_note=COALESCE(p_note,CASE WHEN p_success THEN 'Personal account authentication record deleted by privacy processor.' ELSE 'Privacy processor could not complete account deletion; request returned to the queue.' END)
  WHERE id=p_request_id AND status='in_review';
END; $$;

CREATE OR REPLACE FUNCTION public.control_plane_set_riverways_admin(
  p_user_id uuid,
  p_active boolean DEFAULT true
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, platform, auth, pg_temp
AS $$
BEGIN
  IF COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'role'
       IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  IF p_active THEN
    INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
    VALUES (p_user_id, true, false)
    ON CONFLICT (user_id)
    DO UPDATE SET active = true, updated_at = now();
  ELSE
    UPDATE platform.riverways_admins
       SET active = false,
           updated_at = now()
     WHERE user_id = p_user_id;
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.claim_account_deletion_requests(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.finalize_account_deletion(UUID,BOOLEAN,TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_account_deletion_requests(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.finalize_account_deletion(UUID,BOOLEAN,TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean) TO service_role;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef('public.claim_account_deletion_requests(integer)'::regprocedure)
    INTO v_definition;
  IF position('request.jwt.claims' IN v_definition) = 0
     OR position('current_user <> ''service_role''' IN v_definition) > 0 THEN
    RAISE EXCEPTION 'claim_account_deletion_requests does not authorize the caller JWT role';
  END IF;

  SELECT pg_get_functiondef('public.finalize_account_deletion(uuid,boolean,text)'::regprocedure)
    INTO v_definition;
  IF position('request.jwt.claims' IN v_definition) = 0
     OR position('current_user <> ''service_role''' IN v_definition) > 0 THEN
    RAISE EXCEPTION 'finalize_account_deletion does not authorize the caller JWT role';
  END IF;

  SELECT pg_get_functiondef('public.control_plane_set_riverways_admin(uuid,boolean)'::regprocedure)
    INTO v_definition;
  IF position('request.jwt.claims' IN v_definition) = 0
     OR position('current_user <> ''service_role''' IN v_definition) > 0 THEN
    RAISE EXCEPTION 'control_plane_set_riverways_admin does not authorize the caller JWT role';
  END IF;

  IF has_function_privilege('anon', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service-only RPC EXECUTE grants are not correctly restricted';
  END IF;
END;
$verify$;

COMMIT;
