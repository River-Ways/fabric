-- Final privacy processor RPC authorization closure.
--
-- 998_create_all_missing_tables.sql grants EXECUTE on every public function
-- to authenticated. The earlier deletion-queue migration's local REVOKEs are
-- therefore undone by the later blanket grant. This migration sorts after
-- every existing z-prefixed closure and restores the intended service-only
-- boundary on a fresh replay and on databases where 998 has already run.
--
-- SECURITY DEFINER changes current_user to the function owner. Authorize the
-- trusted Supabase JWT role claim instead; never accept a client-supplied
-- function argument as an authorization signal.

-- Requests without a resolvable organization or an explicit retention policy
-- cannot be safely auto-erased. Keep them visible to the privacy operator.
ALTER TABLE public.account_deletion_requests
  DROP CONSTRAINT IF EXISTS account_deletion_requests_status_check;
ALTER TABLE public.account_deletion_requests
  ADD CONSTRAINT account_deletion_requests_status_check
  CHECK (status IN ('requested','in_review','manual_review','completed','rejected','cancelled'));

-- Treat manual_review as an open request for idempotency: the requester must
-- not be able to create duplicate deletion tickets while an operator is
-- resolving ownership or retention requirements.
DROP INDEX IF EXISTS public.account_deletion_requests_one_open_per_user;
CREATE UNIQUE INDEX account_deletion_requests_one_open_per_user
  ON public.account_deletion_requests (user_id)
  WHERE status IN ('requested','in_review','manual_review');

CREATE OR REPLACE FUNCTION public.request_account_deletion(p_reason TEXT DEFAULT NULL)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $request$
DECLARE
  v_user_id UUID := auth.uid();
  v_email TEXT;
  v_business_id UUID;
  v_owner_of INT := 0;
  v_open public.account_deletion_requests;
  v_row public.account_deletion_requests;
  v_scope JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  SELECT u.email INTO v_email FROM auth.users u WHERE u.id = v_user_id;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.user_id = v_user_id
  ORDER BY s.active DESC, s.created_at DESC
  LIMIT 1;

  IF v_business_id IS NOT NULL THEN
    SELECT COUNT(*) INTO v_owner_of
    FROM public.businesses b
    WHERE b.id = v_business_id
      AND NOT EXISTS (
        SELECT 1 FROM public.staff s2
        WHERE s2.business_id = b.id
          AND s2.role IN ('owner','admin')
          AND s2.user_id <> v_user_id
          AND COALESCE(s2.active, TRUE) IS TRUE
      );
  END IF;

  SELECT * INTO v_open
  FROM public.account_deletion_requests r
  WHERE r.user_id = v_user_id
    AND r.status IN ('requested','in_review','manual_review')
  ORDER BY r.requested_at DESC
  LIMIT 1;

  IF FOUND THEN
    RETURN jsonb_build_object(
      'ok', TRUE,
      'status', v_open.status,
      'request_id', v_open.id,
      'requested_at', v_open.requested_at,
      'already_pending', TRUE,
      'scope', v_open.scope,
      'message', 'A deletion request is already pending or awaiting manual review.'
    );
  END IF;

  v_scope := jsonb_build_object(
    'personal_account_data', 'deletion_request_pending_eligibility_checks',
    'organization_owned_records', 'retained_under_retention_policy',
    'sole_owner_of_business', v_owner_of > 0,
    'requires_ownership_transfer', v_owner_of > 0,
    'note', CASE
      WHEN v_owner_of > 0 THEN
        'Manual review is required because this account is the last active owner/admin. Transfer ownership or assign another active owner/admin before account deletion.'
      ELSE
        'The deletion request is recorded. Personal account processing remains subject to organization retention policy, grace period, ownership checks and legal holds.'
    END
  );

  INSERT INTO public.account_deletion_requests (
    user_id, email, business_id, status, reason, scope
  ) VALUES (
    v_user_id, v_email, v_business_id, 'requested',
    NULLIF(btrim(COALESCE(p_reason, '')), ''), v_scope
  )
  RETURNING * INTO v_row;

  BEGIN
    PERFORM public.emit_business_event(
      v_business_id, 'account_deletion_requested',
      'account_deletion_request', v_row.id,
      jsonb_build_object('request_id', v_row.id, 'sole_owner_of_business', v_owner_of > 0),
      '[]'::jsonb, 'user', v_user_id
    );
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'status', v_row.status,
    'request_id', v_row.id,
    'requested_at', v_row.requested_at,
    'already_pending', FALSE,
    'scope', v_scope,
    'message', 'Deletion request received and recorded for eligibility review.'
  );
END;
$request$;

-- A requester may withdraw a ticket while it is awaiting manual review too.
CREATE OR REPLACE FUNCTION public.cancel_account_deletion()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $cancel$
DECLARE
  v_user_id UUID := auth.uid();
  v_row public.account_deletion_requests;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  UPDATE public.account_deletion_requests
  SET status = 'cancelled', resolution_note = 'Withdrawn by the account holder.'
  WHERE user_id = v_user_id
    AND status IN ('requested','in_review','manual_review')
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', FALSE, 'status', NULL,
      'message', 'No pending deletion request to cancel.');
  END IF;

  RETURN jsonb_build_object('ok', TRUE, 'status', v_row.status,
    'request_id', v_row.id, 'message', 'Deletion request withdrawn.');
END;
$cancel$;

CREATE OR REPLACE FUNCTION public.claim_account_deletion_requests(p_limit INTEGER DEFAULT 25)
RETURNS TABLE (request_id UUID, user_id UUID, email TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $claim$
BEGIN
  IF COALESCE(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.account_deletion_requests r
  SET status = 'manual_review',
      resolution_note = 'Manual privacy review required: no business organization or retention policy could be resolved; no automatic account deletion was attempted.'
  WHERE (r.status = 'requested' OR (r.status = 'in_review' AND r.updated_at <= now() - interval '15 minutes'))
    AND NOT EXISTS (
      SELECT 1
      FROM public.businesses b
      JOIN public.organization_data_retention_policies p ON p.organization_id = b.organization_id
      WHERE b.id = COALESCE(
        (SELECT st.business_id FROM public.staff st
         WHERE st.user_id = r.user_id
         ORDER BY st.active DESC, st.created_at DESC LIMIT 1),
        r.business_id
      )
    );

  UPDATE public.account_deletion_requests r
  SET status = 'manual_review',
      resolution_note = 'Manual privacy review required: this account is the last active owner/admin for its business. Transfer ownership or assign another active owner/admin before account deletion; no automatic deletion was attempted.'
  WHERE (r.status = 'requested' OR (r.status = 'in_review' AND r.updated_at <= now() - interval '15 minutes'))
    AND EXISTS (
      SELECT 1
      FROM public.businesses b
      JOIN public.organization_data_retention_policies p ON p.organization_id = b.organization_id
      WHERE b.id = COALESCE(
        (SELECT st.business_id FROM public.staff st
         WHERE st.user_id = r.user_id
         ORDER BY st.active DESC, st.created_at DESC LIMIT 1),
        r.business_id
      )
        AND p.processing_enabled
        AND r.requested_at + make_interval(days => p.deletion_grace_days) <= now()
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.staff owner_check
      WHERE owner_check.business_id = COALESCE(
        (SELECT st.business_id FROM public.staff st
         WHERE st.user_id = r.user_id
         ORDER BY st.active DESC, st.created_at DESC LIMIT 1),
        r.business_id
      )
        AND owner_check.user_id <> r.user_id
        AND owner_check.role IN ('owner','admin')
        AND COALESCE(owner_check.active, true) IS TRUE
    );

  RETURN QUERY
  WITH eligible AS (
    SELECT r.id, s.business_id, b.organization_id
    FROM public.account_deletion_requests r
    LEFT JOIN LATERAL (
      SELECT st.business_id
      FROM public.staff st
      WHERE st.user_id = r.user_id
      ORDER BY st.active DESC, st.created_at DESC
      LIMIT 1
    ) s ON TRUE
    JOIN public.businesses b ON b.id = COALESCE(s.business_id, r.business_id)
    JOIN public.organization_data_retention_policies p ON p.organization_id = b.organization_id
    WHERE (
        r.status = 'requested'
        OR (r.status = 'in_review' AND r.updated_at <= now() - interval '15 minutes')
      )
      AND p.processing_enabled
      AND r.requested_at + make_interval(days => p.deletion_grace_days) <= now()
      AND NOT EXISTS (
        SELECT 1 FROM public.organization_legal_holds h
        WHERE h.organization_id = b.organization_id AND h.status = 'active'
          AND (h.scope_type = 'organization'
            OR (h.scope_type = 'user' AND h.scope_id = r.user_id)
            OR (h.scope_type = 'business' AND h.scope_id = COALESCE(s.business_id, r.business_id))
            OR (h.scope_type = 'data_domain' AND h.data_domain IN ('account','identity')))
      )
      AND EXISTS (
        SELECT 1 FROM public.staff s2
        WHERE s2.business_id = COALESCE(s.business_id, r.business_id)
          AND s2.role IN ('owner','admin')
          AND s2.user_id <> r.user_id AND COALESCE(s2.active, true) IS TRUE
      )
    ORDER BY r.requested_at
    LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 25), 100))
    FOR UPDATE OF r SKIP LOCKED
  ), claimed AS (
    UPDATE public.account_deletion_requests r
    SET status='in_review',
        resolution_note='Claimed or safely reclaimed by privacy deletion processor after retention and legal-hold checks.'
    FROM eligible e WHERE r.id=e.id
    RETURNING r.id,r.user_id,r.email
  ) SELECT c.id,c.user_id,c.email FROM claimed c;
END; $claim$;

CREATE OR REPLACE FUNCTION public.finalize_account_deletion(p_request_id UUID,p_success BOOLEAN,p_note TEXT DEFAULT NULL)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF COALESCE(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.account_deletion_requests
  SET status=CASE WHEN p_success THEN 'completed' ELSE 'requested' END,
      processed_at=CASE WHEN p_success THEN now() ELSE NULL END,
      resolution_note=COALESCE(p_note,CASE WHEN p_success THEN 'Personal account authentication record deleted by privacy processor.' ELSE 'Privacy processor could not complete account deletion; request returned to the queue.' END)
  WHERE id=p_request_id AND status='in_review';
END; $$;

-- Explicit allowlist: service_role only. Revoke inherited PUBLIC and direct
-- authenticated grants left by the legacy blanket grant.
REVOKE ALL ON FUNCTION public.claim_account_deletion_requests(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.finalize_account_deletion(UUID,BOOLEAN,TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_account_deletion_requests(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.finalize_account_deletion(UUID,BOOLEAN,TEXT) TO service_role;

DO $assert$
BEGIN
  IF has_function_privilege('anon', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'privacy processor authorization closure failed: client role retains EXECUTE';
  END IF;

  IF NOT has_function_privilege('service_role', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'privacy processor authorization closure failed: service_role lacks EXECUTE';
  END IF;
END;
$assert$;
