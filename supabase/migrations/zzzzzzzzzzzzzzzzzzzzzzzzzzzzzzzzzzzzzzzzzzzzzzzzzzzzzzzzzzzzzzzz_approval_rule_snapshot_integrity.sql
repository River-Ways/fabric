-- Freeze the approval chain selected when a request is created.
-- Editing or deleting an approval rule must never silently shorten, lengthen,
-- or reassign an in-flight approval.
ALTER TABLE public.approvals
  ADD COLUMN IF NOT EXISTS approval_rule_id UUID
    REFERENCES public.approval_rules(id) ON DELETE SET NULL;
ALTER TABLE public.approvals
  ADD COLUMN IF NOT EXISTS required_approvers_snapshot JSONB;

CREATE OR REPLACE FUNCTION public.capture_approval_rule_snapshot()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_rule public.approval_rules%ROWTYPE;
  v_approver JSONB;
  v_ordinal BIGINT;
  v_level_text TEXT;
  v_configured RECORD;
BEGIN
  -- Every request starts pending at step one; clients cannot manufacture
  -- pre-approved or arbitrarily long unconfigured approval chains.
  NEW.status := 'pending';
  NEW.current_step := 1;

  SELECT rule.* INTO v_rule
  FROM public.approval_rules rule
  WHERE rule.business_id = NEW.business_id
    AND rule.type = NEW.entity_type
    AND rule.active = TRUE
    AND (rule.min_amount IS NULL OR COALESCE(NEW.amount, 0) >= rule.min_amount)
    AND (rule.max_amount IS NULL OR COALESCE(NEW.amount, 0) < rule.max_amount)
  ORDER BY rule.min_amount DESC NULLS LAST, rule.created_at DESC
  LIMIT 1;

  IF NOT FOUND THEN
    NEW.approval_rule_id := NULL;
    NEW.required_approvers_snapshot := NULL;
    NEW.total_steps := 1;
    RETURN NEW;
  END IF;

  IF jsonb_typeof(v_rule.required_approvers) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'The matching approval rule approvers must be a JSON array'
      USING ERRCODE = '22023';
  END IF;
  IF jsonb_array_length(v_rule.required_approvers) = 0 THEN
    RAISE EXCEPTION 'The matching approval rule must contain at least one approver step'
      USING ERRCODE = '22023';
  END IF;

  FOR v_configured IN
    SELECT configured.approver, configured.ordinal
    FROM jsonb_array_elements(v_rule.required_approvers)
      WITH ORDINALITY AS configured(approver, ordinal)
  LOOP
    v_approver := v_configured.approver;
    v_ordinal := v_configured.ordinal;
    IF jsonb_typeof(v_approver) IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Approval rule step % must be an object', v_ordinal
        USING ERRCODE = '22023';
    END IF;

    v_level_text := NULLIF(BTRIM(v_approver->>'level'), '');
    IF v_level_text IS NOT NULL
       AND (v_level_text !~ '^[1-9][0-9]{0,8}$'
         OR v_level_text::INTEGER <> v_ordinal::INTEGER) THEN
      RAISE EXCEPTION 'Approval rule levels must be sequential starting at 1'
        USING ERRCODE = '22023';
    END IF;

    IF NULLIF(BTRIM(v_approver->>'role'), '') IS NULL
       AND NULLIF(BTRIM(v_approver->>'user_id'), '') IS NULL THEN
      RAISE EXCEPTION 'Approval rule step % must identify a role or user',
        v_ordinal USING ERRCODE = '22023';
    END IF;
  END LOOP;

  NEW.approval_rule_id := v_rule.id;
  NEW.required_approvers_snapshot := v_rule.required_approvers;
  NEW.total_steps := jsonb_array_length(v_rule.required_approvers);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS approvals_capture_rule_snapshot ON public.approvals;
CREATE TRIGGER approvals_capture_rule_snapshot
BEFORE INSERT ON public.approvals
FOR EACH ROW EXECUTE FUNCTION public.capture_approval_rule_snapshot();

CREATE OR REPLACE FUNCTION public.decide_approval_request(
  p_approval_id UUID,
  p_decision TEXT,
  p_comment TEXT DEFAULT NULL
)
RETURNS TABLE (
  decision_status TEXT,
  current_level INTEGER,
  total_levels INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_actor RECORD;
  v_approval public.approvals%ROWTYPE;
  v_next_status TEXT;
  v_next_level INTEGER;
  v_rule_approvers JSONB;
  v_required_approver JSONB;
  v_rule_found BOOLEAN := FALSE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Decision must be approve or reject';
  END IF;
  IF p_decision = 'reject'
     AND length(BTRIM(COALESCE(p_comment, ''))) NOT BETWEEN 8 AND 1000 THEN
    RAISE EXCEPTION 'A rejection reason must contain 8 to 1000 characters';
  END IF;

  SELECT a.* INTO v_approval
  FROM public.approvals a
  WHERE a.id = p_approval_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Approval request not found'; END IF;

  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_approval.business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'You are not a member of this approval business';
  END IF;
  IF v_approval.requester_id = v_actor.id THEN
    RAISE EXCEPTION 'You cannot approve or reject your own request' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.approval_actions prior_action
    WHERE prior_action.approval_id = v_approval.id
      AND prior_action.approver_id = v_actor.id
      AND prior_action.action IN ('approve', 'reject')
  ) THEN
    RAISE EXCEPTION 'You have already acted on this approval request' USING ERRCODE = '42501';
  END IF;
  IF v_approval.status <> 'pending' THEN
    RAISE EXCEPTION 'Approval request is no longer pending';
  END IF;

  -- New requests use an immutable rule snapshot. Rows created before this
  -- migration retain the legacy live-rule fallback until explicitly repaired.
  IF v_approval.required_approvers_snapshot IS NOT NULL THEN
    v_rule_approvers := v_approval.required_approvers_snapshot;
    v_rule_found := TRUE;
  ELSE
    SELECT rule.required_approvers INTO v_rule_approvers
    FROM public.approval_rules rule
    WHERE rule.business_id = v_approval.business_id
      AND rule.type = v_approval.entity_type
      AND rule.active = TRUE
      AND (rule.min_amount IS NULL OR COALESCE(v_approval.amount, 0) >= rule.min_amount)
      AND (rule.max_amount IS NULL OR COALESCE(v_approval.amount, 0) < rule.max_amount)
    ORDER BY rule.min_amount DESC NULLS LAST, rule.created_at DESC
    LIMIT 1;
    v_rule_found := FOUND;
  END IF;

  IF v_rule_found AND jsonb_typeof(COALESCE(v_rule_approvers, 'null'::jsonb)) <> 'array' THEN
    RAISE EXCEPTION 'Approval rule approvers must be a JSON array'
      USING ERRCODE = '22023';
  END IF;

  IF v_rule_found THEN
    SELECT configured.approver INTO v_required_approver
    FROM jsonb_array_elements(COALESCE(v_rule_approvers, '[]'::jsonb))
      WITH ORDINALITY AS configured(approver, ordinal)
    WHERE CASE
      WHEN COALESCE(configured.approver->>'level', '') ~ '^[1-9][0-9]*$'
        THEN (configured.approver->>'level')::INTEGER
      ELSE configured.ordinal::INTEGER
    END = GREATEST(COALESCE(v_approval.current_step, 1), 1)
    LIMIT 1;

    IF v_required_approver IS NULL
       OR (
         NULLIF(v_required_approver->>'user_id', '') IS NULL
         AND NULLIF(v_required_approver->>'role', '') IS NULL
       ) THEN
      RAISE EXCEPTION 'Approval blocked: step % has no configured approver identity',
        GREATEST(COALESCE(v_approval.current_step, 1), 1)
        USING ERRCODE = '42501';
    END IF;
    IF NULLIF(v_required_approver->>'user_id', '') IS NOT NULL
       AND v_required_approver->>'user_id' <> auth.uid()::TEXT THEN
      RAISE EXCEPTION 'Approval blocked: this step is assigned to a different user'
        USING ERRCODE = '42501';
    END IF;
    IF NULLIF(v_required_approver->>'role', '') IS NOT NULL
       AND (v_required_approver->>'role') IS DISTINCT FROM v_actor.role THEN
      RAISE EXCEPTION 'Approval blocked: this step requires the % role',
        v_required_approver->>'role'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  PERFORM 1
  FROM public.enforce_approval(
    v_approval.business_id, v_actor.id, v_approval.entity_type,
    v_approval.entity_id, COALESCE(v_approval.amount, 0), TRUE
  );

  IF v_approval.entity_type NOT IN ('timesheet', 'expense', 'leave', 'purchase_order', 'general') THEN
    RAISE EXCEPTION 'This approval type must be completed in its dedicated Finance workflow';
  END IF;

  IF p_decision = 'approve' THEN
    v_next_level := LEAST(COALESCE(v_approval.current_step, 1) + 1,
      GREATEST(COALESCE(v_approval.total_steps, 1), 1));
    v_next_status := CASE
      WHEN COALESCE(v_approval.current_step, 1) >= GREATEST(COALESCE(v_approval.total_steps, 1), 1)
      THEN 'approved' ELSE 'pending' END;
  ELSE
    v_next_level := COALESCE(v_approval.current_step, 1);
    v_next_status := 'rejected';
  END IF;

  INSERT INTO public.approval_actions (approval_id, step, approver_id, action, comment)
  VALUES (v_approval.id, COALESCE(v_approval.current_step, 1), v_actor.id,
    p_decision, NULLIF(BTRIM(COALESCE(p_comment, '')), ''));

  UPDATE public.approvals
  SET status = v_next_status, current_step = v_next_level, updated_at = NOW()
  WHERE id = v_approval.id;

  IF v_next_status IN ('approved', 'rejected') THEN
    IF v_approval.entity_type = 'timesheet' THEN
      UPDATE public.timesheets
      SET status = CASE WHEN v_next_status = 'approved' THEN 'approved' ELSE 'reopened' END,
          approved_by = v_actor.id,
          approved_at = CASE WHEN v_next_status = 'approved' THEN NOW() ELSE approved_at END,
          rejection_reason = CASE WHEN v_next_status = 'rejected'
            THEN NULLIF(BTRIM(COALESCE(p_comment, '')), '') ELSE NULL END,
          updated_at = NOW()
      WHERE id = v_approval.entity_id
        AND business_id = v_approval.business_id
        AND approval_id = v_approval.id
        AND status = 'submitted';
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Linked timesheet is not submitted or does not match this approval';
      END IF;
    ELSIF v_approval.entity_type = 'expense' THEN
      PERFORM public.decide_expense_claim(v_approval.entity_id, p_decision,
        NULLIF(BTRIM(COALESCE(p_comment, '')), ''));
    ELSIF v_approval.entity_type = 'leave' THEN
      PERFORM public.decide_leave_request(v_approval.entity_id, p_decision,
        NULLIF(BTRIM(COALESCE(p_comment, '')), ''));
    ELSIF v_approval.entity_type = 'purchase_order' THEN
      PERFORM public.transition_purchase_order(v_approval.entity_id,
        CASE WHEN v_next_status = 'approved' THEN 'sent' ELSE 'cancelled' END);
    ELSIF v_approval.entity_type = 'general' THEN
      NULL;
    END IF;
  END IF;

  RETURN QUERY SELECT v_next_status, v_next_level,
    GREATEST(COALESCE(v_approval.total_steps, 1), 1);
END;
$$;

REVOKE ALL ON FUNCTION public.decide_approval_request(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_approval_request(UUID, TEXT, TEXT) TO authenticated;

-- Keep the actionable queue on the same immutable chain as the decision RPC.
CREATE OR REPLACE FUNCTION public.current_actionable_approval_ids()
RETURNS SETOF UUID
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
  SELECT DISTINCT a.id
  FROM public.approvals a
  JOIN public.staff actor
    ON actor.user_id = auth.uid()
   AND actor.business_id = a.business_id
   AND COALESCE(actor.active, TRUE) = TRUE
   AND COALESCE(actor.is_active, TRUE) = TRUE
  WHERE a.status = 'pending'
    AND a.requester_id IS DISTINCT FROM actor.id
    AND NOT EXISTS (
      SELECT 1 FROM public.approval_actions prior_action
      WHERE prior_action.approval_id = a.id
        AND prior_action.approver_id = actor.id
        AND prior_action.action IN ('approve', 'reject')
    )
    AND (
      EXISTS (
        SELECT 1 FROM public.authority_graph direct_authority
        WHERE direct_authority.business_id = a.business_id
          AND direct_authority.staff_id = actor.id
          AND direct_authority.entity_type = a.entity_type
          AND direct_authority.authority_type = 'approve'
          AND direct_authority.is_active = TRUE
          AND COALESCE(direct_authority.scope_type, 'business') = 'business'
          AND (direct_authority.valid_from IS NULL OR direct_authority.valid_from <= NOW())
          AND (direct_authority.valid_until IS NULL OR direct_authority.valid_until > NOW())
          AND (direct_authority.approval_limit IS NULL OR COALESCE(a.amount, 0) <= direct_authority.approval_limit)
      )
      OR EXISTS (
        SELECT 1 FROM public.authority_graph delegated_authority
        WHERE delegated_authority.business_id = a.business_id
          AND delegated_authority.delegate_to = actor.id
          AND delegated_authority.entity_type = a.entity_type
          AND delegated_authority.authority_type = 'approve'
          AND delegated_authority.delegation_active = TRUE
          AND delegated_authority.is_active = TRUE
          AND COALESCE(delegated_authority.scope_type, 'business') = 'business'
          AND (delegated_authority.valid_from IS NULL OR delegated_authority.valid_from <= NOW())
          AND (delegated_authority.valid_until IS NULL OR delegated_authority.valid_until > NOW())
          AND (delegated_authority.approval_limit IS NULL OR COALESCE(a.amount, 0) <= delegated_authority.approval_limit)
      )
    )
    AND (
      (
        a.required_approvers_snapshot IS NOT NULL
        AND EXISTS (
          SELECT 1
          FROM jsonb_array_elements(
            CASE WHEN jsonb_typeof(a.required_approvers_snapshot) = 'array'
              THEN a.required_approvers_snapshot ELSE '[]'::jsonb END
          ) WITH ORDINALITY AS configured(approver, ordinal)
          WHERE CASE
            WHEN COALESCE(configured.approver->>'level', '') ~ '^[1-9][0-9]*$'
              THEN (configured.approver->>'level')::INTEGER
            ELSE configured.ordinal::INTEGER
          END = GREATEST(COALESCE(a.current_step, 1), 1)
            AND (NULLIF(configured.approver->>'role', '') IS NOT NULL
              OR NULLIF(configured.approver->>'user_id', '') IS NOT NULL)
            AND (NULLIF(configured.approver->>'role', '') IS NULL
              OR configured.approver->>'role' IS NOT DISTINCT FROM actor.role)
            AND (NULLIF(configured.approver->>'user_id', '') IS NULL
              OR configured.approver->>'user_id' = actor.user_id::TEXT)
        )
      )
      OR
      (
        a.required_approvers_snapshot IS NULL
        AND NOT EXISTS (
          SELECT 1
          FROM public.approval_rules rule
          WHERE rule.business_id = a.business_id
            AND rule.type = a.entity_type
            AND rule.active = TRUE
            AND (rule.min_amount IS NULL OR COALESCE(a.amount, 0) >= rule.min_amount)
            AND (rule.max_amount IS NULL OR COALESCE(a.amount, 0) < rule.max_amount)
            AND rule.id = (
              SELECT selected.id
              FROM public.approval_rules selected
              WHERE selected.business_id = a.business_id
                AND selected.type = a.entity_type
                AND selected.active = TRUE
                AND (selected.min_amount IS NULL OR COALESCE(a.amount, 0) >= selected.min_amount)
                AND (selected.max_amount IS NULL OR COALESCE(a.amount, 0) < selected.max_amount)
              ORDER BY selected.min_amount DESC NULLS LAST, selected.created_at DESC
              LIMIT 1
            )
            AND NOT EXISTS (
              SELECT 1
              FROM jsonb_array_elements(
                CASE WHEN jsonb_typeof(rule.required_approvers) = 'array'
                  THEN rule.required_approvers ELSE '[]'::jsonb END
              ) WITH ORDINALITY AS configured(approver, ordinal)
              WHERE CASE
                WHEN COALESCE(configured.approver->>'level', '') ~ '^[1-9][0-9]*$'
                  THEN (configured.approver->>'level')::INTEGER
                ELSE configured.ordinal::INTEGER
              END = GREATEST(COALESCE(a.current_step, 1), 1)
                AND (NULLIF(configured.approver->>'role', '') IS NOT NULL
                  OR NULLIF(configured.approver->>'user_id', '') IS NOT NULL)
                AND (NULLIF(configured.approver->>'role', '') IS NULL
                  OR configured.approver->>'role' IS NOT DISTINCT FROM actor.role)
                AND (NULLIF(configured.approver->>'user_id', '') IS NULL
                  OR configured.approver->>'user_id' = actor.user_id::TEXT)
            )
        )
      )
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.separation_of_duties_rules sod_rule
      WHERE sod_rule.business_id = a.business_id
        AND sod_rule.entity_type = a.entity_type
        AND sod_rule.is_active = TRUE
        AND 'approve' = ANY(sod_rule.incompatible_actions)
        AND EXISTS (
          SELECT 1 FROM public.business_events prior_event
          WHERE prior_event.business_id = a.business_id
            AND prior_event.entity_type = a.entity_type
            AND prior_event.entity_id = a.entity_id
            AND prior_event.payload->>'actor_id' = actor.id::TEXT
            AND prior_event.payload->>'action' = ANY(sod_rule.incompatible_actions)
        )
    );
$$;

REVOKE ALL ON FUNCTION public.current_actionable_approval_ids() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_actionable_approval_ids() TO authenticated;
