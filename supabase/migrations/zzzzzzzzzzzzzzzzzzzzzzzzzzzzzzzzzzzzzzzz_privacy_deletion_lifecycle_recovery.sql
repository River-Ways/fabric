-- Recoverable account-deletion processing and safe ownership hand-off.
-- Requests that cannot be safely automated remain visible as requested with an
-- explicit operator note. The processor only deletes an identity after the
-- business has another active owner/admin and its retention policy permits it.

ALTER TABLE public.account_deletion_requests
  ADD COLUMN IF NOT EXISTS processing_started_at timestamptz;

CREATE INDEX IF NOT EXISTS account_deletion_requests_stale_processing_idx
  ON public.account_deletion_requests (processing_started_at)
  WHERE status = 'in_review';

-- Cancellation is safe only before a worker has claimed the request. Once
-- status=in_review, an Auth deletion may already be in flight.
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
  SET status = 'cancelled',
      resolution_note = 'Withdrawn by the account holder before automated processing began.'
  WHERE user_id = v_user_id
    AND status = 'requested'
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RETURN jsonb_build_object(
      'ok', FALSE,
      'status', NULL,
      'message', 'No unclaimed deletion request is available to withdraw. If processing has started, contact the privacy team.'
    );
  END IF;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'status', v_row.status,
    'request_id', v_row.id,
    'message', 'Deletion request withdrawn.'
  );
END;
$cancel$;

CREATE OR REPLACE FUNCTION public.claim_account_deletion_requests(p_limit integer DEFAULT 25)
RETURNS TABLE (request_id uuid, user_id uuid, email text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF COALESCE(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;

  -- Explain why a request is not eligible rather than silently losing it from
  -- the automated queue. A stale in_review lease that is no longer eligible is
  -- released back to requested so the operator can resolve the blocker.
  UPDATE public.account_deletion_requests r
  SET status = CASE
        WHEN r.status = 'in_review'
         AND r.processing_started_at < now() - interval '15 minutes'
        THEN 'requested'
        ELSE r.status
      END,
      processing_started_at = CASE
        WHEN r.status = 'in_review'
         AND r.processing_started_at < now() - interval '15 minutes'
        THEN NULL
        ELSE r.processing_started_at
      END,
      resolution_note = CASE
        WHEN NOT EXISTS (
          SELECT 1 FROM public.staff s
          WHERE s.user_id = r.user_id AND COALESCE(s.active, true) IS TRUE
            AND (r.business_id IS NULL OR s.business_id = r.business_id)
        ) THEN 'Manual review required: this account has no active business membership.'
        WHEN NOT EXISTS (
          SELECT 1
          FROM public.staff s
          JOIN public.businesses b ON b.id = s.business_id
          JOIN public.organization_data_retention_policies p ON p.organization_id = b.organization_id
          WHERE s.user_id = r.user_id
            AND COALESCE(s.active, true) IS TRUE
            AND (r.business_id IS NULL OR s.business_id = r.business_id)
            AND p.processing_enabled
            AND r.requested_at + make_interval(days => p.deletion_grace_days) <= now()
        ) THEN 'Manual review required: business context, an enabled retention policy or the configured grace period is missing.'
        WHEN NOT EXISTS (
          SELECT 1
          FROM public.staff subject
          JOIN public.staff successor
            ON successor.business_id = subject.business_id
           AND successor.user_id <> r.user_id
           AND successor.role IN ('owner','admin')
           AND COALESCE(successor.active, true) IS TRUE
          WHERE subject.user_id = r.user_id
            AND COALESCE(subject.active, true) IS TRUE
            AND (r.business_id IS NULL OR subject.business_id = r.business_id)
        ) THEN 'Manual review required: transfer business ownership to another active owner/admin before account deletion.'
        WHEN EXISTS (
          SELECT 1
          FROM public.staff subject
          JOIN public.businesses b ON b.id = subject.business_id
          JOIN public.organization_legal_holds h ON h.organization_id = b.organization_id
          WHERE subject.user_id = r.user_id
            AND COALESCE(subject.active, true) IS TRUE
            AND (r.business_id IS NULL OR subject.business_id = r.business_id)
            AND h.status = 'active'
            AND (
              h.scope_type = 'organization'
              OR (h.scope_type = 'user' AND h.scope_id = r.user_id)
              OR (h.scope_type = 'business' AND h.scope_id = subject.business_id)
              OR (h.scope_type = 'data_domain' AND h.data_domain IN ('account','identity'))
            )
        ) THEN 'Manual review required: an active legal hold blocks account deletion processing.'
        ELSE r.resolution_note
      END
  WHERE r.status = 'requested'
     OR (
       r.status = 'in_review'
       AND r.processing_started_at < now() - interval '15 minutes'
     );

  RETURN QUERY
  WITH eligible AS (
    SELECT r.id
    FROM public.account_deletion_requests r
    JOIN LATERAL (
      SELECT s.business_id
      FROM public.staff s
      WHERE s.user_id = r.user_id
        AND COALESCE(s.active, true) IS TRUE
        AND (r.business_id IS NULL OR s.business_id = r.business_id)
      ORDER BY COALESCE(s.active, true) DESC, s.created_at DESC
      LIMIT 1
    ) subject ON true
    JOIN public.businesses b ON b.id = subject.business_id
    JOIN public.organization_data_retention_policies p
      ON p.organization_id = b.organization_id
    WHERE (
        r.status = 'requested'
        OR (
          r.status = 'in_review'
          AND r.processing_started_at < now() - interval '15 minutes'
        )
      )
      AND p.processing_enabled
      AND r.requested_at + make_interval(days => p.deletion_grace_days) <= now()
      AND EXISTS (
        SELECT 1
        FROM public.staff successor
        WHERE successor.business_id = subject.business_id
          AND successor.user_id <> r.user_id
          AND successor.role IN ('owner','admin')
          AND COALESCE(successor.active, true) IS TRUE
      )
      AND NOT EXISTS (
        SELECT 1
        FROM public.organization_legal_holds h
        WHERE h.organization_id = b.organization_id
          AND h.status = 'active'
          AND (
            h.scope_type = 'organization'
            OR (h.scope_type = 'user' AND h.scope_id = r.user_id)
            OR (h.scope_type = 'business' AND h.scope_id = subject.business_id)
            OR (h.scope_type = 'data_domain' AND h.data_domain IN ('account','identity'))
          )
      )
    ORDER BY r.requested_at
    LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 25), 100))
    FOR UPDATE OF r SKIP LOCKED
  ), claimed AS (
    UPDATE public.account_deletion_requests r
    SET status = 'in_review',
        processing_started_at = now(),
        resolution_note = 'Claimed by privacy processor after grace-period, legal-hold, retention-policy and successor-owner checks.'
    FROM eligible e
    WHERE r.id = e.id
    RETURNING r.id, r.user_id, r.email
  )
  SELECT c.id, c.user_id, c.email FROM claimed c;
END;
$$;

CREATE OR REPLACE FUNCTION public.finalize_account_deletion(
  p_request_id uuid,
  p_success boolean,
  p_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF COALESCE(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.account_deletion_requests
  SET status = CASE WHEN p_success THEN 'completed' ELSE 'requested' END,
      processed_at = CASE WHEN p_success THEN now() ELSE NULL END,
      processing_started_at = NULL,
      resolution_note = COALESCE(
        p_note,
        CASE WHEN p_success
          THEN 'Personal account authentication record confirmed deleted by privacy processor.'
          ELSE 'Privacy processor could not complete account deletion; request returned to the queue for retry.'
        END
      )
  WHERE id = p_request_id
    AND status = 'in_review';

  -- Repeated success confirmation is intentionally idempotent. This covers a
  -- retry after the status update committed but the worker lost its response.
  IF p_success AND EXISTS (
    SELECT 1 FROM public.account_deletion_requests
    WHERE id = p_request_id AND status = 'completed'
  ) THEN
    RETURN;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.claim_account_deletion_requests(integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.finalize_account_deletion(uuid, boolean, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_account_deletion_requests(integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.finalize_account_deletion(uuid, boolean, text) TO service_role;
