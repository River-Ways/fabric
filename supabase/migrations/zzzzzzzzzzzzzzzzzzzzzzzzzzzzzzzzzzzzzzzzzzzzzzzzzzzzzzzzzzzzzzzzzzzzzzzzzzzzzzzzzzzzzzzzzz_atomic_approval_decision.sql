-- Atomic approval decision boundary.
-- The UI previously wrote approval_actions and approvals in separate requests.
-- A failure between requests could leave an orphan action or a status without
-- its audit row. approval_requests is a read view; mutate canonical approvals.
CREATE OR REPLACE FUNCTION public.decide_approval(
  p_approval_id UUID,
  p_action TEXT,
  p_comment TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_approval public.approvals%ROWTYPE;
  v_actor_id UUID;
  v_next_step INTEGER;
  v_next_status TEXT;
  v_current_step INTEGER;
  v_total_steps INTEGER;
  v_actor_count BIGINT;
  v_authority RECORD;
  v_sod RECORD;
  v_event_type TEXT;
  v_event_id UUID;
  v_event_error TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_action IS NULL OR p_action NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Unsupported approval decision' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_approval
  FROM public.approvals
  WHERE id = p_approval_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Approval not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_approval.business_id;
  IF v_actor_count = 0 THEN
    RAISE EXCEPTION 'Active membership in the approval business is required'
      USING ERRCODE = '42501';
  ELSIF v_actor_count > 1 THEN
    RAISE EXCEPTION 'Ambiguous active staff identity in the approval business'
      USING ERRCODE = '42501';
  END IF;
  SELECT cs.id INTO v_actor_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_approval.business_id;
  IF NOT public.can_act_on_approval(p_approval_id, v_actor_id) THEN
    RAISE EXCEPTION 'You cannot act on this approval' USING ERRCODE = '42501';
  END IF;
  IF v_approval.status <> 'pending' THEN
    RAISE EXCEPTION 'Approval is no longer pending' USING ERRCODE = '55000';
  END IF;

  v_current_step := GREATEST(COALESCE(v_approval.current_step, 1), 1);
  v_total_steps := GREATEST(COALESCE(v_approval.total_steps, 1), 1);

  -- Approval uses the established gate. Final approval is checked again by
  -- the existing BEFORE UPDATE trigger after the action row is inserted.
  IF p_action = 'approve' AND v_current_step < v_total_steps THEN
    PERFORM * FROM public.enforce_approval(
      v_approval.business_id,
      v_actor_id,
      v_approval.entity_type,
      v_approval.entity_id,
      COALESCE(v_approval.amount, 0),
      TRUE
    );
  ELSIF p_action = 'reject' THEN
    -- A rejection still requires approval authority, but separation-of-duties
    -- rules must evaluate the actual 'reject' action, not silently treat it
    -- as 'approve'. This keeps the authority model and action policy distinct.
    SELECT * INTO v_authority
    FROM public.can_approve(
      v_approval.business_id,
      v_actor_id,
      v_approval.entity_type,
      COALESCE(v_approval.amount, 0)
    );
    IF COALESCE(v_authority.can, FALSE) IS NOT TRUE THEN
      RAISE EXCEPTION 'Rejection blocked: %',
        COALESCE(v_authority.reason, 'Insufficient approval authority')
        USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_sod
    FROM public.check_separation_of_duties(
      v_approval.business_id,
      v_actor_id,
      v_approval.entity_type,
      v_approval.entity_id,
      'reject'
    );
    IF COALESCE(v_sod.allowed, FALSE) IS NOT TRUE THEN
      RAISE EXCEPTION 'Rejection blocked: %',
        COALESCE(v_sod.violated_rule, 'Separation of duties violation')
        USING ERRCODE = '42501';
    END IF;
  END IF;

  INSERT INTO public.approval_actions (
    approval_id, step, approver_id, action, comment
  ) VALUES (
    v_approval.id,
    v_current_step,
    v_actor_id,
    p_action,
    NULLIF(BTRIM(COALESCE(p_comment, '')), '')
  );

  v_next_step := v_current_step
    + CASE WHEN p_action = 'approve' THEN 1 ELSE 0 END;
  IF p_action = 'reject' THEN
    v_next_status := 'rejected';
  ELSIF v_current_step >= v_total_steps THEN
    v_next_status := 'approved';
  ELSE
    v_next_status := 'pending';
  END IF;

  UPDATE public.approvals
  SET status = v_next_status,
      current_step = v_next_step,
      updated_at = NOW()
  WHERE id = v_approval.id;

  -- Publish every decision step through the existing durable business event
  -- bus. The emitter dispatches registered handlers and reusable workflows;
  -- failures are retained on the event without rolling back the decision.
  v_event_type := CASE
    WHEN p_action = 'reject' THEN 'approval_rejected'
    WHEN v_next_status = 'approved' THEN 'approval_approved'
    ELSE 'approval_step_approved'
  END;
  v_event_id := public.emit_business_event(
    v_approval.business_id,
    v_event_type,
    'approval',
    v_approval.id,
    jsonb_build_object(
      'approval_id', v_approval.id,
      'decision', p_action,
      'status', v_next_status,
      'entity_type', v_approval.entity_type,
      'entity_id', v_approval.entity_id,
      'step', v_current_step,
      'total_steps', v_total_steps
    ),
    CASE
      WHEN v_approval.entity_id IS NULL THEN '[]'::jsonb
      ELSE jsonb_build_array(jsonb_build_object(
        'entity_type', v_approval.entity_type,
        'entity_id', v_approval.entity_id
      ))
    END,
    'staff',
    v_actor_id,
    NULL,
    NULL
  );
  SELECT processing_error INTO v_event_error
  FROM public.business_events
  WHERE id = v_event_id;

  RETURN jsonb_build_object(
    'approval_id', v_approval.id,
    'status', v_next_status,
    'current_step', v_next_step,
    'total_steps', v_total_steps,
    'event_id', v_event_id,
    'follow_up_error', v_event_error IS NOT NULL
  );
END;
$$;

REVOKE ALL ON FUNCTION public.decide_approval(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_approval(UUID, TEXT, TEXT) TO authenticated;

COMMENT ON FUNCTION public.decide_approval(UUID, TEXT, TEXT) IS
  'Atomically records an approval action, updates the canonical approvals row, and publishes a server-attributed approval event to the durable business event bus. Resolves actor from auth.uid(), locks the approval, checks business membership and existing approval enforcement, and rolls back the decision and event together on any failure. Downstream handler errors remain recorded on the event.';


-- Harden the post-decision protocol entry point as well: the browser may not
-- nominate another staff member as the initiator or attach a run to another
-- business's approval. Preserve the established RPC signature for callers.
CREATE INDEX IF NOT EXISTS idx_action_protocol_runs_approval_id
  ON public.action_protocol_runs (business_id, (context->>'approval_id'))
  WHERE context ? 'approval_id';

-- Internal protocol starter is only callable by the database owner and the
-- event dispatcher. It is bound to a committed approval event and action.
CREATE OR REPLACE FUNCTION public.start_approval_protocol_internal(
  p_business_id UUID,
  p_approval_id UUID,
  p_initiator_id UUID,
  p_event_id UUID
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_event public.business_events%ROWTYPE;
  v_approval public.approvals%ROWTYPE;
  v_action_id UUID;
  v_run_id UUID;
  v_existing_initiator UUID;
  v_context JSONB;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext('approval_protocol'), hashtext(p_approval_id::text));

  SELECT * INTO v_event
  FROM public.business_events be
  WHERE be.id = p_event_id
    AND be.business_id = p_business_id
    AND be.event_type = 'approval_approved'
    AND be.entity_type = 'approval'
    AND be.entity_id = p_approval_id
    AND be.actor_id = p_initiator_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Matching final-approval event is required to start this protocol'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_approval
  FROM public.approvals a
  WHERE a.id = p_approval_id
    AND a.business_id = p_business_id
    AND a.status = 'approved'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only a finally approved request in this business can start its protocol'
      USING ERRCODE = '42501';
  END IF;

  SELECT aa.id INTO v_action_id
  FROM public.approval_actions aa
  WHERE aa.approval_id = p_approval_id
    AND aa.approver_id = p_initiator_id
    AND aa.action = 'approve'
  ORDER BY aa.created_at DESC
  LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No final approval action exists for this initiator'
      USING ERRCODE = '42501';
  END IF;

  SELECT apr.id, apr.initiator_id
  INTO v_run_id, v_existing_initiator
  FROM public.action_protocol_runs apr
  WHERE apr.business_id = p_business_id
    AND apr.context->>'approval_id' = p_approval_id::text
  ORDER BY apr.created_at
  LIMIT 1;
  IF FOUND THEN
    IF v_existing_initiator IS DISTINCT FROM p_initiator_id THEN
      RAISE EXCEPTION 'An existing protocol run has a different initiator'
        USING ERRCODE = '42501';
    END IF;
    RETURN v_run_id;
  END IF;

  v_context := jsonb_build_object(
    'approval_id', v_approval.id,
    'approval_action_id', v_action_id,
    'approval_event_id', v_event.id,
    'business_id', p_business_id,
    'approver_id', p_initiator_id,
    'requester_id', v_approval.requester_id,
    'entity_type', v_approval.entity_type,
    'entity_id', v_approval.entity_id,
    'amount', v_approval.amount,
    'status', v_approval.status,
    'current_step', v_approval.current_step,
    'total_steps', v_approval.total_steps
  );

  INSERT INTO public.action_protocol_runs (
    business_id, initiator_type, initiator_id, understanding, context,
    current_step, risk_level, created_at
  ) VALUES (
    p_business_id,
    'user',
    p_initiator_id,
    format('Approved %s request', COALESCE(v_approval.entity_type, 'business item')),
    v_context,
    'AUTHORIZE',
    'medium',
    NOW()
  ) RETURNING id INTO v_run_id;

  PERFORM public.advance_action_step(
    v_run_id, 'IDENTIFY',
    format('Approval %s identified', v_approval.id),
    jsonb_build_object('approval_id', v_approval.id, 'approval_action_id', v_action_id)
  );
  PERFORM public.advance_action_step(
    v_run_id, 'UNDERSTAND',
    format('Approval for %s loaded', COALESCE(v_approval.entity_type, 'business item')),
    jsonb_build_object(
      'entity_type', v_approval.entity_type,
      'entity_id', v_approval.entity_id,
      'amount', v_approval.amount,
      'requester_id', v_approval.requester_id
    )
  );
  PERFORM public.advance_action_step(
    v_run_id, 'VALIDATE',
    format('Approved status and business scope verified for %s', v_approval.id),
    jsonb_build_object(
      'status', v_approval.status,
      'business_id', p_business_id,
      'approval_event_id', v_event.id
    )
  );
  PERFORM public.advance_action_step(
    v_run_id, 'CONTEXTUALIZE',
    format('Final approver and event evidence attached for %s', v_approval.id),
    jsonb_build_object(
      'approver_id', p_initiator_id,
      'approval_action_id', v_action_id,
      'approval_event_id', v_event.id
    )
  );

  RETURN v_run_id;
END;
$$;

REVOKE ALL ON FUNCTION public.start_approval_protocol_internal(UUID, UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;
COMMENT ON FUNCTION public.start_approval_protocol_internal(UUID, UUID, UUID, UUID) IS
  'Internal idempotent action-protocol starter. Requires the exact final-approval event, approved record and matching approver action; stores decision evidence in the protocol run.';

-- Authenticated wrapper for an approver who needs to retrieve/retry the
-- protocol after the event has been committed.
CREATE OR REPLACE FUNCTION public.start_approval_protocol(
  p_business_id UUID,
  p_approval_id UUID,
  p_initiator_id UUID
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_actor_id UUID;
  v_actor_count BIGINT;
  v_event_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.get_current_staff() cs
  WHERE cs.business_id = p_business_id;
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active staff identity in this business is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT cs.id INTO v_actor_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = p_business_id;
  IF p_initiator_id IS DISTINCT FROM v_actor_id THEN
    RAISE EXCEPTION 'Protocol initiator must be the authenticated staff member'
      USING ERRCODE = '42501';
  END IF;

  SELECT be.id INTO v_event_id
  FROM public.business_events be
  WHERE be.business_id = p_business_id
    AND be.event_type = 'approval_approved'
    AND be.entity_type = 'approval'
    AND be.entity_id = p_approval_id
    AND be.actor_id = v_actor_id
  LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'The durable final-approval event is missing'
      USING ERRCODE = '42501';
  END IF;

  RETURN public.start_approval_protocol_internal(
    p_business_id, p_approval_id, v_actor_id, v_event_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.start_approval_protocol(UUID, UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_approval_protocol(UUID, UUID, UUID) TO authenticated;
COMMENT ON FUNCTION public.start_approval_protocol(UUID, UUID, UUID) IS
  'Idempotently retrieves or starts the action protocol for a finally approved request in the caller business, bound to the caller and its durable approval event.';

-- The event dispatcher starts the protocol even if the browser closes after
-- the approval decision. The internal function is not exposed to API roles.
CREATE OR REPLACE FUNCTION public.handler_start_approval_protocol(p_event_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_event public.business_events%ROWTYPE;
  v_approval_id UUID;
BEGIN
  SELECT * INTO v_event
  FROM public.business_events be
  WHERE be.id = p_event_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Approval event % not found', p_event_id;
  END IF;
  IF v_event.event_type <> 'approval_approved' THEN
    RETURN;
  END IF;

  v_approval_id := NULLIF(v_event.payload->>'approval_id', '')::UUID;
  IF v_approval_id IS NULL THEN
    RAISE EXCEPTION 'Final-approval event % is missing its approval_id', p_event_id;
  END IF;

  PERFORM public.start_approval_protocol_internal(
    v_event.business_id, v_approval_id, v_event.actor_id, v_event.id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.handler_start_approval_protocol(UUID)
  FROM PUBLIC, anon, authenticated, service_role;
COMMENT ON FUNCTION public.handler_start_approval_protocol(UUID) IS
  'Internal business-event handler that starts the idempotent action protocol from a final approval event.';

-- Keep approval outcomes on the canonical event bus. Final approval starts
-- its action protocol through the dispatcher; no browser follow-up is needed.
INSERT INTO public.business_event_handlers(event_type, handler_fn, run_order, description)
VALUES
  ('approval_step_approved', 'handler_update_entity_freshness', 10, 'Refresh approval freshness after an intermediate decision'),
  ('approval_approved', 'handler_update_entity_freshness', 10, 'Refresh approval freshness after final approval'),
  ('approval_approved', 'handler_start_approval_protocol', 20, 'Start the idempotent action protocol from final approval evidence'),
  ('approval_rejected', 'handler_update_entity_freshness', 10, 'Refresh approval freshness after rejection')
ON CONFLICT (event_type, handler_fn) DO NOTHING;

-- Schedule retries only after the approval protocol handler is registered.
-- If pg_cron is unavailable, the service-role worker remains callable.
DO $$
BEGIN
  IF to_regclass('cron.job') IS NULL THEN
    RAISE NOTICE 'pg_cron is unavailable; approval retry worker remains service_role callable';
  ELSIF NOT EXISTS (
    SELECT 1 FROM cron.job WHERE jobname = 'avenize-failed-approval-events'
  ) THEN
    PERFORM cron.schedule(
      'avenize-failed-approval-events',
      '*/5 * * * *',
      'SELECT public.retry_failed_approval_events(50);'
    );
  END IF;
EXCEPTION
  WHEN undefined_table OR undefined_function OR invalid_schema_name OR undefined_column OR insufficient_privilege THEN
    RAISE NOTICE 'pg_cron could not be scheduled; approval retry worker remains service_role callable';
END
$$;

