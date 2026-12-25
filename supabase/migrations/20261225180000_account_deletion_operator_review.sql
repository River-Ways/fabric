-- Add a server-authorized operator review path for account-deletion requests.
-- This migration does not delete data and does not provide a false "complete"
-- action. Completion remains blocked until the documented processing runbook
-- has been executed and independently evidenced.

ALTER TABLE public.account_deletion_requests
  ADD COLUMN IF NOT EXISTS reviewed_by UUID,
  ADD COLUMN IF NOT EXISTS reviewed_at TIMESTAMPTZ;

CREATE OR REPLACE FUNCTION public.riverways_account_deletion_queue(
  p_status TEXT DEFAULT NULL,
  p_limit INT DEFAULT 100
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_rows JSONB;
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RETURN jsonb_build_object('authorized', FALSE, 'requests', '[]'::jsonb);
  END IF;

  SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.requested_at), '[]'::jsonb)
  INTO v_rows
  FROM (
    SELECT r.id, r.user_id, r.email, r.business_id, r.status, r.reason,
           r.scope, r.requested_at, r.reviewed_by, r.reviewed_at,
           r.processed_at, r.resolution_note
    FROM public.account_deletion_requests r
    WHERE p_status IS NULL OR r.status = p_status
    ORDER BY r.requested_at
    LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 100), 500))
  ) t;

  RETURN jsonb_build_object('authorized', TRUE, 'requests', v_rows);
END;
$$;

CREATE OR REPLACE FUNCTION public.riverways_review_account_deletion_request(
  p_request_id UUID,
  p_decision TEXT,
  p_resolution_note TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_row public.account_deletion_requests;
  v_note TEXT := NULLIF(left(btrim(COALESCE(p_resolution_note, '')), 1000), '');
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RETURN jsonb_build_object('ok', FALSE, 'authorized', FALSE);
  END IF;

  IF p_decision IS NULL OR p_decision NOT IN ('in_review', 'rejected') THEN
    RETURN jsonb_build_object('ok', FALSE, 'code', 'invalid_decision');
  END IF;

  IF p_decision = 'rejected' AND v_note IS NULL THEN
    RETURN jsonb_build_object('ok', FALSE, 'code', 'resolution_note_required');
  END IF;

  IF p_decision = 'in_review' AND v_note IS NULL THEN
    v_note := 'Your account-deletion request is being reviewed by the privacy team.';
  END IF;

  UPDATE public.account_deletion_requests
  SET status = p_decision,
      reviewed_by = auth.uid(),
      reviewed_at = now(),
      resolution_note = v_note,
      updated_at = now()
  WHERE id = p_request_id
    AND status IN ('requested', 'in_review')
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', FALSE, 'code', 'request_not_open');
  END IF;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'request_id', v_row.id,
    'status', v_row.status,
    'reviewed_at', v_row.reviewed_at,
    'resolution_note', v_row.resolution_note
  );
END;
$$;

REVOKE ALL ON FUNCTION public.riverways_account_deletion_queue(TEXT, INT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.riverways_review_account_deletion_request(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_account_deletion_queue(TEXT, INT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.riverways_review_account_deletion_request(UUID, TEXT, TEXT) TO authenticated;

COMMENT ON FUNCTION public.riverways_account_deletion_queue(TEXT, INT) IS
  'Riverways-admin-only reader for account deletion requests. Returns only the bounded request queue and no processing evidence.';
COMMENT ON FUNCTION public.riverways_review_account_deletion_request(UUID, TEXT, TEXT) IS
  'Riverways-admin-only status transition to in_review or rejected. It never marks a request completed and never deletes data.';
