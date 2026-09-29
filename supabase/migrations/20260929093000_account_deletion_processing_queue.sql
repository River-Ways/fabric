-- Controlled privacy processing queue for account-deletion requests.
CREATE OR REPLACE FUNCTION public.claim_account_deletion_requests(p_limit INTEGER DEFAULT 25)
RETURNS TABLE (request_id UUID, user_id UUID, email TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF current_user <> 'service_role' THEN RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501'; END IF;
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
  IF current_user <> 'service_role' THEN RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501'; END IF;
  UPDATE public.account_deletion_requests
  SET status=CASE WHEN p_success THEN 'completed' ELSE 'requested' END,
      processed_at=CASE WHEN p_success THEN now() ELSE NULL END,
      resolution_note=COALESCE(p_note,CASE WHEN p_success THEN 'Personal account authentication record deleted by privacy processor.' ELSE 'Privacy processor could not complete account deletion; request returned to the queue.' END)
  WHERE id=p_request_id AND status='in_review';
END; $$;

REVOKE ALL ON FUNCTION public.claim_account_deletion_requests(INTEGER) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.finalize_account_deletion(UUID,BOOLEAN,TEXT) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.claim_account_deletion_requests(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.finalize_account_deletion(UUID,BOOLEAN,TEXT) TO service_role;
