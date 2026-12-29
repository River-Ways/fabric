-- Avenize AI Operations control plane.
-- Owner/admin-only pause/resume with an immutable, tenant-scoped event ledger.
-- Client UI is not an authorization boundary; the RPC and RLS policies are.

CREATE TABLE IF NOT EXISTS public.ai_agent_control_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  agent_id uuid,
  event_scope text NOT NULL DEFAULT 'agent' CHECK (event_scope IN ('agent','business')),
  actor_staff_id uuid NOT NULL,
  actor_user_id uuid NOT NULL,
  previous_is_active boolean NOT NULL,
  new_is_active boolean NOT NULL,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ai_agent_control_events_reason_length
    CHECK (reason IS NULL OR length(reason) <= 500)
);

CREATE INDEX IF NOT EXISTS idx_ai_agent_control_events_business_created
  ON public.ai_agent_control_events (business_id, created_at DESC);

ALTER TABLE public.ai_agent_control_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS ai_agent_control_events_member_read
  ON public.ai_agent_control_events;
CREATE POLICY ai_agent_control_events_member_read
  ON public.ai_agent_control_events
  FOR SELECT TO authenticated
  USING (
    business_id IN (SELECT business_id FROM public.get_current_staff())
  );

REVOKE ALL ON public.ai_agent_control_events FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.ai_agent_control_events TO authenticated;

-- Replace the historical membership-only FOR ALL policy. Members retain
-- read access through ai_agents_viewable; only owners/admins may mutate agents.
DROP POLICY IF EXISTS ai_agents_managing ON public.ai_agents;
DROP POLICY IF EXISTS ai_agents_owner_admin_manage ON public.ai_agents;
CREATE POLICY ai_agents_owner_admin_manage
  ON public.ai_agents
  FOR ALL TO authenticated
  USING (
    business_id IN (
      SELECT business_id FROM public.get_current_staff()
      WHERE role IN ('owner', 'admin')
    )
  )
  WITH CHECK (
    business_id IN (
      SELECT business_id FROM public.get_current_staff()
      WHERE role IN ('owner', 'admin')
    )
  );

CREATE TABLE IF NOT EXISTS public.ai_agent_control_state (
  business_id uuid PRIMARY KEY REFERENCES public.businesses(id) ON DELETE CASCADE,
  is_paused boolean NOT NULL DEFAULT false,
  updated_by_staff_id uuid REFERENCES public.staff(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.ai_agent_control_state ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS ai_agent_control_state_member_read ON public.ai_agent_control_state;
CREATE POLICY ai_agent_control_state_member_read
  ON public.ai_agent_control_state
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()));
REVOKE ALL ON public.ai_agent_control_state FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.ai_agent_control_state TO authenticated;

CREATE OR REPLACE FUNCTION public.set_ai_agents_active(
  p_business_id uuid,
  p_is_active boolean,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $set_ai_agents_active$
DECLARE
  v_actor_staff_id uuid;
  v_changed integer := 0;
  v_previous_paused boolean := false;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authenticated business owner/admin required'
      USING ERRCODE = '42501';
  END IF;

  SELECT cs.id
    INTO v_actor_staff_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = p_business_id
    AND cs.role IN ('owner', 'admin')
  LIMIT 1;

  IF v_actor_staff_id IS NULL THEN
    RAISE EXCEPTION 'Only this business owner or admin may pause or resume AI agents'
      USING ERRCODE = '42501';
  END IF;

  IF p_business_id IS NULL OR p_is_active IS NULL THEN
    RAISE EXCEPTION 'Business and target agent state are required'
      USING ERRCODE = '22004';
  END IF;

  IF p_reason IS NOT NULL AND length(p_reason) > 500 THEN
    RAISE EXCEPTION 'Reason must be 500 characters or fewer'
      USING ERRCODE = '22023';
  END IF;

  -- Ensure a row exists, then serialize concurrent pause/resume commands
  -- on that business's state row before computing the audit transition.
  INSERT INTO public.ai_agent_control_state (business_id, is_paused, updated_by_staff_id, updated_at)
  VALUES (p_business_id, FALSE, v_actor_staff_id, now())
  ON CONFLICT (business_id) DO NOTHING;

  SELECT is_paused INTO v_previous_paused
    FROM public.ai_agent_control_state
   WHERE business_id = p_business_id
   FOR UPDATE;
  v_previous_paused := COALESCE(v_previous_paused, FALSE);

  UPDATE public.ai_agent_control_state
     SET is_paused = NOT p_is_active,
         updated_by_staff_id = v_actor_staff_id,
         updated_at = now()
   WHERE business_id = p_business_id;

  IF v_previous_paused IS DISTINCT FROM NOT p_is_active THEN
    INSERT INTO public.ai_agent_control_events (
      business_id, agent_id, event_scope, actor_staff_id, actor_user_id,
      previous_is_active, new_is_active, reason
    ) VALUES (
      p_business_id, NULL, 'business', v_actor_staff_id, auth.uid(),
      NOT v_previous_paused, p_is_active, NULLIF(btrim(p_reason), '')
    );
  END IF;

  WITH changed AS (
    UPDATE public.ai_agents
       SET is_active = p_is_active
     WHERE business_id = p_business_id
       AND is_active IS DISTINCT FROM p_is_active
    RETURNING id
  )
  INSERT INTO public.ai_agent_control_events (
    business_id, agent_id, event_scope, actor_staff_id, actor_user_id,
    previous_is_active, new_is_active, reason
  )
  SELECT
    p_business_id, changed.id, 'agent', v_actor_staff_id, auth.uid(),
    NOT p_is_active, p_is_active, NULLIF(btrim(p_reason), '')
  FROM changed;

  GET DIAGNOSTICS v_changed = ROW_COUNT;

  RETURN jsonb_build_object(
    'business_id', p_business_id,
    'is_active', p_is_active,
    'is_paused', NOT p_is_active,
    'changed_count', v_changed
  );
END;
$set_ai_agents_active$;

REVOKE ALL ON FUNCTION public.set_ai_agents_active(uuid, boolean, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_ai_agents_active(uuid, boolean, text)
  TO authenticated;

COMMENT ON FUNCTION public.set_ai_agents_active(uuid, boolean, text) IS
  'Atomically pauses or resumes every AI agent in one business. Authenticated owner/admin only; every changed agent receives an immutable control event.';

-- Enforce the pause at the Sarah execution claim boundary. Approvals may still
-- be reviewed while paused, but no new Sarah action can transition to executing.
-- A claim already committed before a pause is in-flight and may finish.
CREATE OR REPLACE FUNCTION public.claim_sarah_action(p_run_id UUID, p_action_payload JSONB)
RETURNS TABLE(run_id UUID, status TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $claim_sarah_action$
DECLARE
  v_run public.sarah_action_runs%ROWTYPE;
  v_staff_id UUID;
  v_is_paused BOOLEAN := FALSE;
BEGIN
  SELECT * INTO v_run
    FROM public.sarah_action_runs
   WHERE id = p_run_id
   FOR UPDATE;
  IF v_run.id IS NULL THEN
    RAISE EXCEPTION 'Sarah action run not found';
  END IF;

  SELECT id INTO v_staff_id
    FROM public.staff
   WHERE business_id = v_run.business_id
     AND user_id = auth.uid()
     AND is_active = TRUE
   LIMIT 1;
  IF v_staff_id IS NULL OR v_staff_id <> v_run.requester_id THEN
    RAISE EXCEPTION 'Only the requesting user may execute this Sarah action'
      USING ERRCODE = '42501';
  END IF;

  -- Materialize the default unpaused row before taking the shared lock.
  -- Without this insert, a first-ever claim can observe no row and race a
  -- concurrent first pause, bypassing the pause gate.
  INSERT INTO public.ai_agent_control_state (business_id)
  VALUES (v_run.business_id)
  ON CONFLICT (business_id) DO NOTHING;

  SELECT state.is_paused
    INTO v_is_paused
    FROM public.ai_agent_control_state state
   WHERE state.business_id = v_run.business_id
   FOR SHARE;

  IF COALESCE(v_is_paused, FALSE) THEN
    RAISE EXCEPTION 'AI agent operations are paused by a business owner/admin. Resume agents before starting new Sarah actions.'
      USING ERRCODE = '55000';
  END IF;

  IF v_run.expires_at IS NOT NULL AND v_run.expires_at <= NOW() THEN
    UPDATE public.sarah_action_runs
       SET status = 'expired', updated_at = NOW()
     WHERE id = v_run.id;
    RAISE EXCEPTION 'Sarah action expired';
  END IF;
  IF v_run.approval_required AND v_run.status <> 'approved' THEN
    RAISE EXCEPTION 'Sarah action has not been approved';
  END IF;
  IF NOT v_run.approval_required AND v_run.status NOT IN ('requested','approved') THEN
    RAISE EXCEPTION 'Sarah action is not executable';
  END IF;
  IF v_run.action_payload IS DISTINCT FROM COALESCE(p_action_payload,'{}'::JSONB) THEN
    RAISE EXCEPTION 'Sarah action payload does not match the approved request';
  END IF;

  UPDATE public.sarah_action_runs
     SET status = 'executing', updated_at = NOW()
   WHERE id = v_run.id;
  RETURN QUERY SELECT v_run.id, 'executing'::TEXT;
END;
$claim_sarah_action$;

REVOKE ALL ON FUNCTION public.claim_sarah_action(UUID, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_sarah_action(UUID, JSONB) TO authenticated;

COMMENT ON FUNCTION public.claim_sarah_action(UUID, JSONB) IS
  'Claims a Sarah action only when the requesting member is authorized, the payload/approval/expiry checks pass, and the business AI operations pause state is clear.';
