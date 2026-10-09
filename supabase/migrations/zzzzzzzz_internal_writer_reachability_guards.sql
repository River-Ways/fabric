-- Guard the remaining anon-reachable unguarded writers.
--
-- Found by scripts/check_rpc_authorization.py, which flags the intersection
-- that matters: SECURITY DEFINER + executable by anon + writes a table + no
-- authorization expression in the body. The database is authoritative for the
-- anon half (several migrations revoke with dynamic pg_proc sweeps that no
-- static scan can follow).
--
-- save_meeting_decisions was confirmed by exploit: with no session at all,
-- save_meeting_decisions(<tenant-B meeting>, '[{"text":"INJECTED: approve the
-- payout"}]') wrote a decision row into another tenant's meeting. It derives
-- the business from the meeting id and never checks the caller, the same shape
-- as approve_requisition and create_portal_session.
--
-- expire_recordings and run_integrity_repairs_internal are internal
-- maintenance paths with no client caller anywhere in the repository: the
-- first is a retention sweep, the second a self-healing repair. Neither is
-- part of the product surface, so they are closed to anon AND authenticated
-- and left to the service role.

-- --------------------------------------------------------------------------
-- save_meeting_decisions — membership guard
--
-- Legitimately invoked by the transcription pipeline running as the service
-- role, so a server-side call with no JWT stays allowed; a browser session
-- must be a member of the meeting's business.
-- --------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.save_meeting_decisions(
  p_meeting_id UUID,
  p_decisions JSONB DEFAULT NULL,
  p_actions JSONB DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_business_id UUID;
  v_dec_count INT := 0;
  v_act_count INT := 0;
  v_dec JSONB;
  v_act JSONB;
BEGIN
  SELECT business_id INTO v_business_id FROM public.meetings WHERE id = p_meeting_id;
  IF v_business_id IS NULL THEN
    RETURN jsonb_build_object('error', 'Meeting not found');
  END IF;

  -- Server-side sessions (no JWT: the service role, triggers, cron) are
  -- authorized by design; a browser session must be a member of the meeting's
  -- business.
  IF (COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub') IS NOT NULL THEN
    PERFORM 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = v_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Decisions
  IF p_decisions IS NOT NULL THEN
    FOR v_dec IN SELECT * FROM jsonb_array_elements(p_decisions) LOOP
      INSERT INTO public.meeting_decisions (business_id, meeting_id, decision_text, rationale, timestamp_ms, status)
      VALUES (v_business_id, p_meeting_id,
        v_dec->>'text', v_dec->>'rationale',
        NULLIF((v_dec->>'timestamp_ms')::bigint, NULL),
        COALESCE(v_dec->>'status', 'decided'));
      v_dec_count := v_dec_count + 1;
    END LOOP;
  END IF;

  -- Actions
  IF p_actions IS NOT NULL THEN
    FOR v_act IN SELECT * FROM jsonb_array_elements(p_actions) LOOP
      INSERT INTO public.meeting_actions (business_id, meeting_id, action_text, assignee_id, due_date, priority, status, timestamp_ms)
      VALUES (v_business_id, p_meeting_id,
        v_act->>'text',
        NULLIF(v_act->>'assignee_id', '')::uuid,
        NULLIF(v_act->>'due_date', '')::date,
        COALESCE(v_act->>'priority', 'medium'),
        COALESCE(v_act->>'status', 'open'),
        NULLIF(v_act->>'timestamp_ms', '')::bigint);
      v_act_count := v_act_count + 1;
    END LOOP;
  END IF;

  RETURN jsonb_build_object(
    'decisions_saved', v_dec_count,
    'actions_saved', v_act_count
  );
END;
$fn$;

REVOKE ALL ON FUNCTION public.save_meeting_decisions(UUID, JSONB, JSONB) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.save_meeting_decisions(UUID, JSONB, JSONB) TO authenticated;

COMMENT ON FUNCTION public.save_meeting_decisions(UUID, JSONB, JSONB) IS
  'Saves extracted meeting decisions and actions. Requires membership of the meeting''s business for browser sessions; server-side (service role) calls are allowed.';

-- --------------------------------------------------------------------------
-- Internal maintenance: service role only.
--
-- expire_recordings is a retention sweep across every business's recordings.
-- run_integrity_repairs_internal drives self-healing. Neither is reachable
-- from the product, and neither can be scoped to a single tenant, so the
-- correct boundary is "not callable by a client at all".
-- --------------------------------------------------------------------------
DO $do$
BEGIN
  IF to_regprocedure('public.expire_recordings()') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.expire_recordings() FROM anon, authenticated, PUBLIC';
  END IF;
  IF to_regprocedure('public.run_integrity_repairs_internal()') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.run_integrity_repairs_internal() FROM anon, authenticated, PUBLIC';
  END IF;
END
$do$;
