-- Privacy deletion must account for every active business membership.
-- A request is eligible only when every linked business has an enabled retention
-- policy, its grace period has elapsed, no applicable legal hold exists, and
-- the requester is not the sole owner/admin of any business.

CREATE OR REPLACE FUNCTION public.request_account_deletion(p_reason TEXT DEFAULT NULL)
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
  v_primary_business_id UUID;
  v_open public.account_deletion_requests;
  v_row public.account_deletion_requests;
  v_scope JSONB;
  v_business_id UUID;
  v_requires_transfer BOOLEAN;
  v_note TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  SELECT u.email INTO v_email FROM auth.users u WHERE u.id = v_user_id;

  SELECT COALESCE(array_agg(DISTINCT s.business_id ORDER BY s.business_id), ARRAY[]::UUID[])
  INTO v_business_ids
  FROM public.staff s
  WHERE s.user_id = v_user_id
    AND COALESCE(s.is_active, s.active, TRUE) IS TRUE;

  IF cardinality(v_business_ids) > 0 THEN
    v_primary_business_id := v_business_ids[1];
  END IF;

  SELECT COALESCE(array_agg(ids.business_id ORDER BY ids.business_id), ARRAY[]::UUID[])
  INTO v_sole_owner_business_ids
  FROM unnest(v_business_ids) AS ids(business_id)
  WHERE EXISTS (
    SELECT 1 FROM public.staff own
    WHERE own.business_id = ids.business_id
      AND own.user_id = v_user_id
      AND own.role IN ('owner', 'admin')
      AND COALESCE(own.is_active, own.active, TRUE) IS TRUE
  )
  AND NOT EXISTS (
    SELECT 1 FROM public.staff other_owner
    WHERE other_owner.business_id = ids.business_id
      AND other_owner.user_id <> v_user_id
      AND other_owner.role IN ('owner', 'admin')
      AND COALESCE(other_owner.is_active, other_owner.active, TRUE) IS TRUE
  );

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

  v_requires_transfer := cardinality(v_sole_owner_business_ids) > 0;
  v_note := CASE
    WHEN v_requires_transfer THEN
      'You are the only owner or administrator of one or more businesses. Each affected business needs another active owner or administrator before account closure; organization-owned records remain subject to retention and legal holds.'
    WHEN cardinality(v_business_ids) = 0 THEN
      'No active business membership is linked to this account. The request requires privacy-operator review before account closure.'
    ELSE
      'Personal account data is scheduled for review and deletion. All linked businesses are checked for retention policies, ownership requirements and legal holds; organization-owned records are retained where required.'
  END;

  v_scope := jsonb_build_object(
    'personal_account_data', 'scheduled_for_deletion',
    'organization_owned_records', 'retained_under_retention_policy',
    'business_ids', to_jsonb(v_business_ids),
    'business_count', cardinality(v_business_ids),
    'sole_owner_business_ids', to_jsonb(v_sole_owner_business_ids),
    'requires_ownership_transfer', v_requires_transfer,
    'requires_manual_review', cardinality(v_business_ids) = 0,
    'note', v_note
  );

  INSERT INTO public.account_deletion_requests (
    user_id, email, business_id, status, reason, scope
  ) VALUES (
    v_user_id, v_email, v_primary_business_id, 'requested',
    NULLIF(btrim(COALESCE(p_reason, '')), ''), v_scope
  )
  RETURNING * INTO v_row;

  FOREACH v_business_id IN ARRAY v_business_ids LOOP
    BEGIN
      PERFORM public.emit_business_event(
        v_business_id,
        'account_deletion_requested',
        'account_deletion_request',
        v_row.id,
        jsonb_build_object(
          'request_id', v_row.id,
          'business_count', cardinality(v_business_ids),
          'requires_ownership_transfer', v_requires_transfer
        ),
        '[]'::jsonb,
        'user',
        v_user_id
      );
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
  END LOOP;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'status', v_row.status,
    'request_id', v_row.id,
    'requested_at', v_row.requested_at,
    'already_pending', FALSE,
    'scope', v_scope,
    'message', v_note
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.account_deletion_retention_check(p_request_id UUID)
RETURNS TABLE(
  eligible BOOLEAN,
  blocked_by_legal_hold BOOLEAN,
  grace_period_elapsed BOOLEAN,
  retention_policy_enabled BOOLEAN,
  explanation TEXT
)
LANGUAGE sql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
WITH req AS (
  SELECT r.* FROM public.account_deletion_requests r WHERE r.id = p_request_id
), memberships AS (
  SELECT
    s.business_id,
    b.organization_id,
    p.organization_id IS NOT NULL AS has_policy,
    COALESCE(p.processing_enabled, FALSE) AS processing_enabled,
    COALESCE(p.deletion_grace_days, 30) AS deletion_grace_days,
    (req.requested_at + make_interval(days => COALESCE(p.deletion_grace_days, 30))) <= now() AS grace_elapsed,
    EXISTS (
      SELECT 1 FROM public.organization_legal_holds h
      WHERE h.organization_id = b.organization_id
        AND h.status = 'active'
        AND (
          h.scope_type = 'organization'
          OR (h.scope_type = 'user' AND h.scope_id = req.user_id)
          OR (h.scope_type = 'business' AND h.scope_id = s.business_id)
          OR (h.scope_type = 'data_domain' AND h.data_domain IN ('account', 'identity'))
        )
    ) AS has_legal_hold,
    (
      EXISTS (
        SELECT 1 FROM public.staff own
        WHERE own.business_id = s.business_id
          AND own.user_id = req.user_id
          AND own.role IN ('owner', 'admin')
          AND COALESCE(own.is_active, own.active, TRUE) IS TRUE
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.staff other_owner
        WHERE other_owner.business_id = s.business_id
          AND other_owner.user_id <> req.user_id
          AND other_owner.role IN ('owner', 'admin')
          AND COALESCE(other_owner.is_active, other_owner.active, TRUE) IS TRUE
      )
    ) AS sole_owner
  FROM req
  JOIN public.staff s
    ON s.user_id = req.user_id
   AND COALESCE(s.is_active, s.active, TRUE) IS TRUE
  LEFT JOIN public.businesses b ON b.id = s.business_id
  LEFT JOIN public.organization_data_retention_policies p ON p.organization_id = b.organization_id
), summary AS (
  SELECT
    COUNT(*)::INTEGER AS membership_count,
    COALESCE(bool_or(NOT has_policy OR NOT processing_enabled), FALSE) AS policy_blocked,
    COALESCE(bool_or(NOT grace_elapsed), FALSE) AS grace_blocked,
    COALESCE(bool_or(has_legal_hold), FALSE) AS hold_blocked,
    COALESCE(bool_or(sole_owner), FALSE) AS ownership_blocked
  FROM memberships
)
SELECT
  (membership_count > 0 AND NOT policy_blocked AND NOT grace_blocked AND NOT hold_blocked AND NOT ownership_blocked) AS eligible,
  hold_blocked AS blocked_by_legal_hold,
  (membership_count > 0 AND NOT grace_blocked) AS grace_period_elapsed,
  (membership_count > 0 AND NOT policy_blocked) AS retention_policy_enabled,
  CASE
    WHEN membership_count = 0 THEN 'No active business membership is linked; manual privacy review is required.'
    WHEN hold_blocked THEN 'Processing is blocked by an active legal hold in at least one linked business.'
    WHEN ownership_blocked THEN 'The requester is the sole active owner or administrator of at least one linked business.'
    WHEN policy_blocked THEN 'At least one linked business has no enabled organization retention policy.'
    WHEN grace_blocked THEN 'The deletion grace period has not elapsed for every linked business.'
    ELSE 'Every linked business passed retention, grace-period, ownership and legal-hold checks.'
  END AS explanation
FROM summary;
$$;

CREATE OR REPLACE FUNCTION public.claim_account_deletion_requests(p_limit INTEGER DEFAULT 25)
RETURNS TABLE(request_id UUID, user_id UUID, email TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  WITH eligible AS (
    SELECT r.id
    FROM public.account_deletion_requests r
    WHERE r.status = 'requested'
      AND EXISTS (
        SELECT 1
        FROM public.staff s
        JOIN public.businesses b ON b.id = s.business_id
        JOIN public.organization_data_retention_policies p ON p.organization_id = b.organization_id
        WHERE s.user_id = r.user_id
          AND COALESCE(s.is_active, s.active, TRUE) IS TRUE
          AND p.processing_enabled
      )
      AND NOT EXISTS (
        SELECT 1
        FROM public.staff s
        LEFT JOIN public.businesses b ON b.id = s.business_id
        LEFT JOIN public.organization_data_retention_policies p ON p.organization_id = b.organization_id
        WHERE s.user_id = r.user_id
          AND COALESCE(s.is_active, s.active, TRUE) IS TRUE
          AND (
            b.id IS NULL
            OR p.organization_id IS NULL
            OR NOT p.processing_enabled
            OR r.requested_at + make_interval(days => COALESCE(p.deletion_grace_days, 30)) > now()
            OR EXISTS (
              SELECT 1 FROM public.organization_legal_holds h
              WHERE h.organization_id = b.organization_id
                AND h.status = 'active'
                AND (
                  h.scope_type = 'organization'
                  OR (h.scope_type = 'user' AND h.scope_id = r.user_id)
                  OR (h.scope_type = 'business' AND h.scope_id = s.business_id)
                  OR (h.scope_type = 'data_domain' AND h.data_domain IN ('account', 'identity'))
                )
            )
            OR (
              EXISTS (
                SELECT 1 FROM public.staff own
                WHERE own.business_id = s.business_id
                  AND own.user_id = r.user_id
                  AND own.role IN ('owner', 'admin')
                  AND COALESCE(own.is_active, own.active, TRUE) IS TRUE
              )
              AND NOT EXISTS (
                SELECT 1 FROM public.staff other_owner
                WHERE other_owner.business_id = s.business_id
                  AND other_owner.user_id <> r.user_id
                  AND other_owner.role IN ('owner', 'admin')
                  AND COALESCE(other_owner.is_active, other_owner.active, TRUE) IS TRUE
              )
            )
          )
      )
    ORDER BY r.requested_at
    LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 25), 100))
    FOR UPDATE OF r SKIP LOCKED
  ), claimed AS (
    UPDATE public.account_deletion_requests r
    SET status = 'in_review',
        resolution_note = 'Claimed by privacy processor after all linked business retention, grace-period, ownership and legal-hold checks.'
    FROM eligible e
    WHERE r.id = e.id
    RETURNING r.id, r.user_id, r.email
  )
  SELECT c.id, c.user_id, c.email FROM claimed c;
END;
$$;

CREATE OR REPLACE FUNCTION public.finalize_account_deletion(
  p_request_id UUID,
  p_success BOOLEAN,
  p_note TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;
  IF p_success IS NULL THEN
    RAISE EXCEPTION 'Deletion result is required';
  END IF;
  UPDATE public.account_deletion_requests
  SET status = CASE WHEN p_success THEN 'completed' ELSE 'requested' END,
      processed_at = CASE WHEN p_success THEN now() ELSE NULL END,
      resolution_note = COALESCE(
        p_note,
        CASE WHEN p_success
          THEN 'Personal account authentication record deleted by privacy processor.'
          ELSE 'Privacy processor could not complete account deletion; request returned to the queue.'
        END
      )
  WHERE id = p_request_id AND status = 'in_review';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Deletion request is not in review or does not exist';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.request_account_deletion(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_account_deletion(TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.account_deletion_retention_check(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.account_deletion_retention_check(UUID) TO authenticated;
REVOKE ALL ON FUNCTION public.claim_account_deletion_requests(INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_account_deletion_requests(INTEGER) TO service_role;
REVOKE ALL ON FUNCTION public.finalize_account_deletion(UUID, BOOLEAN, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.finalize_account_deletion(UUID, BOOLEAN, TEXT) TO service_role;

COMMENT ON FUNCTION public.request_account_deletion(TEXT) IS
  'Records an idempotent deletion request and captures every active business membership, sole-owner dependency and manual-review condition.';
COMMENT ON FUNCTION public.account_deletion_retention_check(UUID) IS
  'Checks every active business membership for policy, grace period, legal holds and sole-owner constraints; eligible is true only when all pass.';
COMMENT ON FUNCTION public.claim_account_deletion_requests(INTEGER) IS
  'Service-role-only queue claim; a personal account is claimable only when every active linked business passes retention, ownership and legal-hold checks.';
COMMENT ON FUNCTION public.finalize_account_deletion(UUID, BOOLEAN, TEXT) IS
  'Service-role-only completion/failure transition for a claimed account deletion request.';
