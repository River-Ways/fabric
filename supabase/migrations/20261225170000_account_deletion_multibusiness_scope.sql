-- Make account-deletion scope correct for users with multiple business memberships.
-- This migration records every active business and every business where the
-- requester is the only active owner/admin. It never deletes data.

CREATE OR REPLACE FUNCTION public.request_account_deletion(
  p_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_email TEXT;
  v_business_ids UUID[] := ARRAY[]::UUID[];
  v_sole_owner_business_ids UUID[] := ARRAY[]::UUID[];
  v_business_id UUID;
  v_owner_of INT := 0;
  v_open public.account_deletion_requests;
  v_row public.account_deletion_requests;
  v_scope JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  SELECT u.email INTO v_email
  FROM auth.users u
  WHERE u.id = v_user_id;

  -- Include all active memberships, not an arbitrary first staff row.
  SELECT COALESCE(
    array_agg(DISTINCT s.business_id ORDER BY s.business_id),
    ARRAY[]::UUID[]
  )
  INTO v_business_ids
  FROM public.staff s
  WHERE s.user_id = v_user_id
    AND COALESCE(s.active, TRUE) IS TRUE
    AND COALESCE(s.is_active, TRUE) IS TRUE;

  v_business_id := v_business_ids[1];

  -- Ownership transfer is required for every business where this user is the
  -- last active owner/admin. Other businesses remain represented in scope.
  SELECT COALESCE(
    array_agg(DISTINCT s.business_id ORDER BY s.business_id),
    ARRAY[]::UUID[]
  )
  INTO v_sole_owner_business_ids
  FROM public.staff s
  WHERE s.user_id = v_user_id
    AND s.role IN ('owner', 'admin')
    AND COALESCE(s.active, TRUE) IS TRUE
    AND COALESCE(s.is_active, TRUE) IS TRUE
    AND NOT EXISTS (
      SELECT 1
      FROM public.staff s2
      WHERE s2.business_id = s.business_id
        AND s2.role IN ('owner', 'admin')
        AND s2.user_id <> v_user_id
        AND COALESCE(s2.active, TRUE) IS TRUE
        AND COALESCE(s2.is_active, TRUE) IS TRUE
    );

  v_owner_of := cardinality(v_sole_owner_business_ids);

  SELECT * INTO v_open
  FROM public.account_deletion_requests r
  WHERE r.user_id = v_user_id
    AND r.status IN ('requested', 'in_review')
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
      'message', 'A deletion request is already pending for this account.'
    );
  END IF;

  v_scope := jsonb_build_object(
    'personal_account_data', 'pending_privacy_review',
    'organization_owned_records', 'retained_under_retention_policy',
    'business_ids', to_jsonb(v_business_ids),
    'business_count', cardinality(v_business_ids),
    'sole_owner_business_ids', to_jsonb(v_sole_owner_business_ids),
    'sole_owner_of_business', v_owner_of > 0,
    'requires_ownership_transfer', v_owner_of > 0,
    'note', CASE
      WHEN v_owner_of > 0 THEN
        'This request needs ownership transfer in every listed sole-owner business before account closure. The request is pending privacy review; no data has been erased. Organization-owned records remain subject to retention and legal-hold rules.'
      ELSE
        'The request is pending privacy review; no data has been erased. Organization-owned records remain subject to retention and legal-hold rules.'
    END
  );

  INSERT INTO public.account_deletion_requests (
    user_id, email, business_id, status, reason, scope
  ) VALUES (
    v_user_id,
    v_email,
    v_business_id,
    'requested',
    NULLIF(btrim(COALESCE(p_reason, '')), ''),
    v_scope
  )
  RETURNING * INTO v_row;

  BEGIN
    PERFORM public.emit_business_event(
      v_business_id,
      'account_deletion_requested',
      'account_deletion_request',
      v_row.id,
      jsonb_build_object(
        'request_id', v_row.id,
        'business_ids', to_jsonb(v_business_ids),
        'sole_owner_business_ids', to_jsonb(v_sole_owner_business_ids)
      ),
      '[]'::jsonb,
      'user',
      v_user_id
    );
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'status', v_row.status,
    'request_id', v_row.id,
    'requested_at', v_row.requested_at,
    'already_pending', FALSE,
    'scope', v_scope,
    'message', 'Deletion request received. It is pending privacy review; no data has been erased.'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.request_account_deletion(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_account_deletion(TEXT) TO authenticated;

DO $verify$
DECLARE
  v_definition TEXT;
BEGIN
  SELECT pg_get_functiondef('public.request_account_deletion(text)'::regprocedure)
  INTO v_definition;

  IF v_definition NOT ILIKE '%sole_owner_business_ids%'
     OR v_definition NOT ILIKE '%business_ids%'
     OR v_definition NOT ILIKE '%pending_privacy_review%' THEN
    RAISE EXCEPTION 'account deletion request scope contract is incomplete';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'request_account_deletion'
      AND p.prosecdef IS TRUE
  ) THEN
    RAISE EXCEPTION 'request_account_deletion must remain SECURITY DEFINER';
  END IF;
END
$verify$;

COMMENT ON FUNCTION public.request_account_deletion(TEXT) IS
  'Records an idempotent data-subject request for the authenticated caller, including all active business memberships and every sole-owner business. It does not erase data; privacy review, ownership transfer, retention and legal-hold checks remain required.';
