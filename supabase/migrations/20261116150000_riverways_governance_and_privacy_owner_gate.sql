-- Governance control-plane operations and account-deletion PII remain
-- platform-owner only until a narrower purpose-specific role is justified.
CREATE OR REPLACE FUNCTION public._governance_guard()
RETURNS boolean
LANGUAGE sql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT public.has_riverways_permission('platform.governance');
$$;

CREATE OR REPLACE FUNCTION public.riverways_account_deletion_queue(
        p_status TEXT DEFAULT NULL,
        p_limit  INT  DEFAULT 100
      )
      RETURNS JSONB
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = public, pg_temp
      AS $body$
      DECLARE
        v_rows JSONB;
      BEGIN
        IF NOT public.has_riverways_permission('platform.governance') THEN
          RETURN jsonb_build_object('authorized', FALSE, 'requests', '[]'::jsonb);
        END IF;

        SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.requested_at), '[]'::jsonb)
        INTO v_rows
        FROM (
          SELECT r.id, r.user_id, r.email, r.business_id, r.status, r.reason,
                 r.scope, r.requested_at, r.processed_at, r.resolution_note
          FROM public.account_deletion_requests r
          WHERE (p_status IS NULL OR r.status = p_status)
          ORDER BY r.requested_at
          LIMIT GREATEST(1, LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200))
        ) t;

        RETURN jsonb_build_object('authorized', TRUE, 'requests', v_rows);
      END;
      $body$;

-- The shared guard is an internal SECURITY DEFINER helper, not a client RPC.
REVOKE ALL ON FUNCTION public._governance_guard() FROM PUBLIC, anon, authenticated;

-- Preserve authenticated RPC access while keeping the PII queue owner-gated
-- inside the function body. Do not leave an implicit PUBLIC execute grant.
REVOKE ALL ON FUNCTION public.riverways_account_deletion_queue(text,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_account_deletion_queue(text,integer) TO authenticated;
