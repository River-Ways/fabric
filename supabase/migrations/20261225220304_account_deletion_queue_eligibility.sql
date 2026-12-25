-- Correct account-deletion ownership eligibility and make unprocessable
-- requests explicit manual-review cases rather than implying auto-deletion.
CREATE OR REPLACE FUNCTION public.request_account_deletion(
  p_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_user_id     UUID := auth.uid();
  v_email       TEXT;
  v_business_id UUID;
  v_organization_id UUID;
  v_processing_enabled BOOLEAN := FALSE;
  v_owner_of    INT := 0;
  v_open        public.account_deletion_requests;
  v_row         public.account_deletion_requests;
  v_scope       JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  -- The caller's own email; never a client-supplied value.
  SELECT u.email INTO v_email FROM auth.users u WHERE u.id = v_user_id;

  -- Membership context, if any. A user with no staff row (abandoned
  -- onboarding, or an account already offboarded) can still request deletion.
  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.user_id = v_user_id
  ORDER BY s.created_at NULLS LAST
  LIMIT 1;

  -- Resolve the business retention policy. Requests without a business context
  -- or enabled policy remain visible for manual privacy review; they are never
  -- silently treated as automatically scheduled.
  IF v_business_id IS NOT NULL THEN
    SELECT b.organization_id INTO v_organization_id
    FROM public.businesses b WHERE b.id = v_business_id;

    SELECT COALESCE((
      SELECT p.processing_enabled
      FROM public.organization_data_retention_policies p
      WHERE p.organization_id = v_organization_id
    ), FALSE) INTO v_processing_enabled;
  END IF;

  -- Ownership transfer is required only when the requester is themselves an
  -- active owner/admin and no other active owner/admin remains.
  IF v_business_id IS NOT NULL THEN
    SELECT COUNT(*) INTO v_owner_of
    FROM public.businesses b
    WHERE b.id = v_business_id
      AND EXISTS (
        SELECT 1 FROM public.staff requester
        WHERE requester.business_id = b.id
          AND requester.user_id = v_user_id
          AND requester.role IN ('owner','admin')
          AND COALESCE(requester.active, TRUE) IS TRUE
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.staff other_owner
        WHERE other_owner.business_id = b.id
          AND other_owner.role IN ('owner','admin')
          AND other_owner.user_id <> v_user_id
          AND COALESCE(other_owner.active, TRUE) IS TRUE
      );
  END IF;

  SELECT * INTO v_open
  FROM public.account_deletion_requests r
  WHERE r.user_id = v_user_id
    AND r.status IN ('requested','in_review')
  ORDER BY r.requested_at DESC
  LIMIT 1;

  -- Idempotent: re-requesting returns the pending request instead of nesting a
  -- second one, so the UI's status read-back stays truthful.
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
    'personal_account_data', CASE
      WHEN v_owner_of > 0 THEN 'ownership_transfer_required'
      WHEN v_business_id IS NULL OR NOT v_processing_enabled THEN 'manual_review_required'
      ELSE 'scheduled_for_deletion'
    END,
    'organization_owned_records', 'retained_under_retention_policy',
    'sole_owner_of_business', v_owner_of > 0,
    'requires_ownership_transfer', v_owner_of > 0,
    'manual_review_required', (v_business_id IS NULL OR NOT v_processing_enabled),
    'note', CASE
      WHEN v_owner_of > 0 THEN
        'You are the only active owner/admin of this business. Another active owner/admin must be assigned before the account can be closed; business records remain retained under the retention policy.'
      WHEN v_business_id IS NULL THEN
        'No business membership is associated with this account. The request is received and requires manual privacy review; no automatic deletion will occur.'
      WHEN NOT v_processing_enabled THEN
        'No enabled organization retention policy is configured. The request is received and requires manual privacy review; no automatic deletion will occur.'
      ELSE
        'Personal account data is scheduled for deletion after the grace period and legal-hold checks. Organization-owned records are retained under the retention policy.'
    END
  );

  INSERT INTO public.account_deletion_requests (
    user_id, email, business_id, status, reason, scope
  ) VALUES (
    v_user_id, v_email, v_business_id, 'requested',
    NULLIF(btrim(COALESCE(p_reason, '')), ''), v_scope
  )
  RETURNING * INTO v_row;

  -- Best-effort operational visibility. A telemetry failure must never fail a
  -- data-subject request, so this is isolated.
  BEGIN
    PERFORM public.emit_business_event(
      v_business_id, 'account_deletion_requested',
      'account_deletion_request', v_row.id,
      jsonb_build_object(
        'request_id', v_row.id,
        'sole_owner_of_business', v_owner_of > 0,
        'manual_review_required', (v_business_id IS NULL OR NOT v_processing_enabled)
      ),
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
    'message', CASE
      WHEN v_owner_of > 0 THEN 'Deletion request received; ownership transfer is required.'
      WHEN v_business_id IS NULL OR NOT v_processing_enabled THEN 'Deletion request received; manual privacy review is required.'
      ELSE 'Deletion request received.'
    END
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.claim_account_deletion_requests(p_limit INTEGER DEFAULT 25)
RETURNS TABLE (request_id UUID, user_id UUID, email TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $function$
BEGIN
  IF COALESCE(auth.jwt()->>'role', '') <> 'service_role' THEN RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501'; END IF;
  RETURN QUERY
  WITH eligible AS (
    SELECT r.id
    FROM public.account_deletion_requests r
    JOIN public.staff s ON s.user_id = r.user_id AND s.business_id = r.business_id
    JOIN public.businesses b ON b.id = r.business_id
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
      AND NOT (
        EXISTS (
          SELECT 1 FROM public.staff requester
          WHERE requester.business_id = r.business_id
            AND requester.user_id = r.user_id
            AND requester.role IN ('owner','admin')
            AND COALESCE(requester.active, true) IS TRUE
        )
        AND NOT EXISTS (
          SELECT 1 FROM public.staff other_owner
          WHERE other_owner.business_id = r.business_id
            AND other_owner.role IN ('owner','admin')
            AND other_owner.user_id <> r.user_id
            AND COALESCE(other_owner.active, true) IS TRUE
        )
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
END; $function$;

REVOKE ALL ON FUNCTION public.claim_account_deletion_requests(INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_account_deletion_requests(INTEGER) TO service_role;

CREATE OR REPLACE FUNCTION public.account_deletion_retention_check(p_request_id uuid)
RETURNS TABLE(eligible boolean,blocked_by_legal_hold boolean,grace_period_elapsed boolean,retention_policy_enabled boolean,explanation text)
LANGUAGE sql SECURITY INVOKER SET search_path TO public,pg_temp AS $function$
WITH req AS (
 SELECT r.*, COALESCE(s.business_id, r.business_id) AS effective_business_id, b.organization_id
 FROM public.account_deletion_requests r
 LEFT JOIN LATERAL (
   SELECT s.business_id
   FROM public.staff s
   WHERE s.user_id = r.user_id
   ORDER BY s.active DESC, s.created_at DESC
   LIMIT 1
 ) s ON true
 LEFT JOIN public.businesses b ON b.id = COALESCE(s.business_id, r.business_id)
 WHERE r.id = p_request_id
), policy AS (
 SELECT p.*
 FROM public.organization_data_retention_policies p
 JOIN req r ON r.organization_id = p.organization_id
), hold AS (
 SELECT h.id
 FROM public.organization_legal_holds h
 JOIN req r ON r.organization_id = h.organization_id
 WHERE h.status = 'active'
   AND (
     h.scope_type = 'organization'
     OR (h.scope_type = 'user' AND h.scope_id = r.user_id)
     OR (h.scope_type = 'business' AND h.scope_id = r.effective_business_id)
     OR (h.scope_type = 'data_domain' AND h.data_domain IN ('account','identity'))
   )
 LIMIT 1
), owner_context AS (
 SELECT
   EXISTS (
     SELECT 1 FROM public.staff requester
     WHERE requester.business_id = req.effective_business_id
       AND requester.user_id = req.user_id
       AND requester.role IN ('owner','admin')
       AND COALESCE(requester.active, true) IS TRUE
   ) AS requester_is_owner,
   EXISTS (
     SELECT 1 FROM public.staff other_owner
     WHERE other_owner.business_id = req.effective_business_id
       AND other_owner.user_id <> req.user_id
       AND other_owner.role IN ('owner','admin')
       AND COALESCE(other_owner.active, true) IS TRUE
   ) AS other_active_owner
 FROM req
)
SELECT (
         hold.id IS NULL
         AND COALESCE(policy.processing_enabled, false)
         AND (req.requested_at + make_interval(days => COALESCE(policy.deletion_grace_days, 30))) <= now()
         AND NOT (owner_context.requester_is_owner AND NOT owner_context.other_active_owner)
       ),
       hold.id IS NOT NULL,
       (req.requested_at + make_interval(days => COALESCE(policy.deletion_grace_days, 30))) <= now(),
       COALESCE(policy.processing_enabled, false),
       CASE
         WHEN hold.id IS NOT NULL THEN 'Processing is blocked by an active legal hold.'
         WHEN policy.organization_id IS NULL THEN 'No organization retention policy is configured.'
         WHEN NOT COALESCE(policy.processing_enabled, false) THEN 'Retention processing is disabled for this organization.'
         WHEN owner_context.requester_is_owner AND NOT owner_context.other_active_owner THEN 'Processing is blocked until another active owner/admin is assigned.'
         WHEN (req.requested_at + make_interval(days => COALESCE(policy.deletion_grace_days, 30))) > now() THEN 'Deletion grace period has not elapsed.'
         ELSE 'No active legal hold blocks processing, a surviving owner/admin exists where required, and the grace period has elapsed.'
       END
FROM req
LEFT JOIN policy ON true
LEFT JOIN hold ON true
LEFT JOIN owner_context ON true;
$function$;

