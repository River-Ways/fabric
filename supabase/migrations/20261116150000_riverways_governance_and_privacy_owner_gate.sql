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
          LIMIT LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200)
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

-- SECURITY DEFINER governance RPCs must keep temporary schemas behind the
-- trusted application schema to prevent temporary-object name shadowing.
ALTER FUNCTION public.log_governance_event(text,text,text,text,text,jsonb,uuid,uuid,text)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.create_incident(text,text,text,text,text,uuid)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.transition_incident(uuid,text,text)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.incidents_feed(integer)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.governance_overview()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.create_human_decision(text,text,text,jsonb,jsonb,boolean)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.decide_human_decision(uuid,text,text)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.decisions_feed(text,integer)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.queue_autonomy_action(text,integer,integer,jsonb,integer,jsonb)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.record_autonomy_attempt(uuid,boolean,text)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.autonomy_feed(integer)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.record_audit(text,text,text,jsonb,jsonb,text,text,jsonb,jsonb)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.search_audit(text,text,integer)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.publish_compliance_report(jsonb,text,text)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.governance_self_health()
  SET search_path = public, pg_temp;
