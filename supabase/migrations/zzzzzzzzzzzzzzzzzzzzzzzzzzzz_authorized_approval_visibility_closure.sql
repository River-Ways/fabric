-- Final migration-order closure: the earlier zzz RLS policy closure replaced
-- the authority-aware queue function with a requester/prior-actor/admin-only
-- version. Keep this after every existing lexical closure migration.

CREATE OR REPLACE FUNCTION public.current_visible_approval_ids()
RETURNS SETOF UUID
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
  SELECT DISTINCT a.id
  FROM public.approvals a
  WHERE EXISTS (
    SELECT 1
    FROM public.staff requester
    WHERE requester.id = a.requester_id
      AND requester.user_id = auth.uid()
      AND requester.business_id = a.business_id
      AND COALESCE(requester.active, TRUE) = TRUE
      AND COALESCE(requester.is_active, TRUE) = TRUE
  )
  OR EXISTS (
    SELECT 1
    FROM public.approval_actions aa
    JOIN public.staff prior_actor ON prior_actor.id = aa.approver_id
    WHERE aa.approval_id = a.id
      AND prior_actor.user_id = auth.uid()
      AND prior_actor.business_id = a.business_id
      AND COALESCE(prior_actor.active, TRUE) = TRUE
      AND COALESCE(prior_actor.is_active, TRUE) = TRUE
  )
  OR EXISTS (
    SELECT 1
    FROM public.staff approver
    JOIN public.authority_graph authority
      ON authority.business_id = a.business_id
     AND authority.staff_id = approver.id
     AND authority.entity_type = a.entity_type
     AND authority.authority_type = 'approve'
     AND authority.is_active = TRUE
     AND COALESCE(authority.scope_type, 'business') = 'business'
     AND (authority.valid_from IS NULL OR authority.valid_from <= NOW())
     AND (authority.valid_until IS NULL OR authority.valid_until > NOW())
     AND (authority.approval_limit IS NULL OR COALESCE(a.amount, 0) <= authority.approval_limit)
    WHERE approver.user_id = auth.uid()
      AND approver.business_id = a.business_id
      AND COALESCE(approver.active, TRUE) = TRUE
      AND COALESCE(approver.is_active, TRUE) = TRUE
  )
  OR EXISTS (
    SELECT 1
    FROM public.staff delegate
    JOIN public.authority_graph authority
      ON authority.business_id = a.business_id
     AND authority.delegate_to = delegate.id
     AND authority.entity_type = a.entity_type
     AND authority.authority_type = 'approve'
     AND authority.delegation_active = TRUE
     AND authority.is_active = TRUE
     AND COALESCE(authority.scope_type, 'business') = 'business'
     AND (authority.valid_from IS NULL OR authority.valid_from <= NOW())
     AND (authority.valid_until IS NULL OR authority.valid_until > NOW())
     AND (authority.approval_limit IS NULL OR COALESCE(a.amount, 0) <= authority.approval_limit)
    WHERE delegate.user_id = auth.uid()
      AND delegate.business_id = a.business_id
      AND COALESCE(delegate.active, TRUE) = TRUE
      AND COALESCE(delegate.is_active, TRUE) = TRUE
  )
  OR EXISTS (
    SELECT 1
    FROM public.staff admin
    WHERE admin.user_id = auth.uid()
      AND admin.business_id = a.business_id
      AND admin.role IN ('owner', 'admin')
      AND COALESCE(admin.active, TRUE) = TRUE
      AND COALESCE(admin.is_active, TRUE) = TRUE
  );
$$;

REVOKE ALL ON FUNCTION public.current_visible_approval_ids() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_visible_approval_ids() TO authenticated, service_role;

-- Enforcement decisions can contain amounts, entity references and internal
-- authority/SoD reasoning. The historical "all businesses" policies were
-- broader than tenant scope and are not needed by any client surface.
DROP POLICY IF EXISTS enforcement_log_viewable ON public.approval_enforcement_logs;
DROP POLICY IF EXISTS enforcement_log_managing ON public.approval_enforcement_logs;
REVOKE ALL ON TABLE public.approval_enforcement_logs FROM PUBLIC, anon, authenticated;


-- Approval authority is only effective within its active window and at
-- business scope. Branch/department/team/record scopes fail closed until an
-- entity-specific scope resolver exists; the legacy implementation ignored
-- these scope fields and accidentally promoted scoped grants to whole-business
-- approval power.
CREATE OR REPLACE FUNCTION public.can_approve(
  p_business_id UUID,
  p_staff_id UUID,
  p_entity_type TEXT,
  p_amount NUMERIC DEFAULT 0
)
RETURNS TABLE(can BOOLEAN, via UUID, approval_limit NUMERIC, reason TEXT)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_authority RECORD;
  v_limit NUMERIC;
BEGIN
  IF p_business_id IS NULL OR p_staff_id IS NULL OR p_entity_type IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     )
     OR NOT EXISTS (
       SELECT 1 FROM public.staff target
       WHERE target.id = p_staff_id
         AND target.business_id = p_business_id
         AND COALESCE(target.active, TRUE) = TRUE
         AND COALESCE(target.is_active, TRUE) = TRUE
     ) THEN
    RETURN QUERY SELECT FALSE, NULL::UUID, NULL::NUMERIC, 'caller or approver is not an active member of this business';
    RETURN;
  END IF;

  SELECT * INTO v_authority
  FROM public.authority_graph authority
  WHERE authority.business_id = p_business_id
    AND authority.staff_id = p_staff_id
    AND authority.entity_type = p_entity_type
    AND authority.authority_type = 'approve'
    AND authority.is_active = TRUE
    AND COALESCE(authority.scope_type, 'business') = 'business'
    AND (authority.valid_from IS NULL OR authority.valid_from <= NOW())
    AND (authority.valid_until IS NULL OR authority.valid_until > NOW())
  ORDER BY authority.approval_limit DESC NULLS LAST
  LIMIT 1;

  IF v_authority.id IS NOT NULL THEN
    v_limit := COALESCE(v_authority.approval_limit, p_amount);
    IF COALESCE(p_amount, 0) <= v_limit THEN
      RETURN QUERY SELECT TRUE, v_authority.staff_id, v_authority.approval_limit, 'within direct business authority';
      RETURN;
    END IF;
  END IF;

  SELECT * INTO v_authority
  FROM public.authority_graph authority
  WHERE authority.business_id = p_business_id
    AND authority.delegate_to = p_staff_id
    AND authority.entity_type = p_entity_type
    AND authority.authority_type = 'approve'
    AND authority.delegation_active = TRUE
    AND authority.is_active = TRUE
    AND COALESCE(authority.scope_type, 'business') = 'business'
    AND (authority.valid_from IS NULL OR authority.valid_from <= NOW())
    AND (authority.valid_until IS NULL OR authority.valid_until > NOW())
  ORDER BY authority.approval_limit DESC NULLS LAST
  LIMIT 1;

  IF v_authority.id IS NOT NULL THEN
    v_limit := COALESCE(v_authority.approval_limit, p_amount);
    IF COALESCE(p_amount, 0) <= v_limit THEN
      RETURN QUERY SELECT TRUE, v_authority.staff_id, v_authority.approval_limit, 'within delegated business authority';
      RETURN;
    END IF;
  END IF;

  RETURN QUERY SELECT FALSE, NULL::UUID, NULL::NUMERIC, 'no currently effective business-scoped authority';
END;
$$;

REVOKE ALL ON FUNCTION public.can_approve(UUID, UUID, TEXT, NUMERIC) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.can_approve(UUID, UUID, TEXT, NUMERIC) TO service_role;

-- Keep the actionable queue in parity with the decision gate. Otherwise the
-- UI can advertise future-dated or out-of-scope authority as actionable.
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
      SELECT 1
      FROM public.approval_actions prior_action
      WHERE prior_action.approval_id = a.id
        AND prior_action.approver_id = actor.id
        AND prior_action.action IN ('approve', 'reject')
    )
    AND (
      EXISTS (
        SELECT 1
        FROM public.authority_graph direct_authority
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
        SELECT 1
        FROM public.authority_graph delegated_authority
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
    AND NOT EXISTS (
      SELECT 1
      FROM public.separation_of_duties_rules sod_rule
      WHERE sod_rule.business_id = a.business_id
        AND sod_rule.entity_type = a.entity_type
        AND sod_rule.is_active = TRUE
        AND 'approve' = ANY(sod_rule.incompatible_actions)
        AND EXISTS (
          SELECT 1
          FROM public.business_events prior_event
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

-- Defense in depth: helper guards can return zero rows for a non-member. The
-- enforcement gate must treat a missing/NULL verdict as DENY, never as PASS.
CREATE OR REPLACE FUNCTION public.enforce_approval(
  p_business_id UUID,
  p_approver_id UUID,
  p_entity_type TEXT,
  p_entity_id UUID,
  p_amount NUMERIC DEFAULT NULL,
  p_blocking BOOLEAN DEFAULT FALSE
)
RETURNS TABLE(allowed BOOLEAN, blocked_reasons TEXT[], authority_reason TEXT, sod_reason TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_auth RECORD;
  v_sod RECORD;
  v_reasons TEXT[] := '{}'::TEXT[];
  v_auth_ok BOOLEAN := FALSE;
  v_sod_ok BOOLEAN := FALSE;
  v_approval_id UUID;
  v_authority_reason TEXT := 'Approver is not an active member of the approval business';
  v_sod_reason TEXT := 'Approver is not an active member of the approval business';
BEGIN
  IF p_business_id IS NULL OR p_approver_id IS NULL OR p_entity_type IS NULL OR p_entity_id IS NULL THEN
    RAISE EXCEPTION 'Approval enforcement requires a complete business, approver and entity context'
      USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
       SELECT 1 FROM public.staff actor
       WHERE actor.id = p_approver_id
         AND actor.business_id = p_business_id
         AND COALESCE(actor.active, TRUE) = TRUE
         AND COALESCE(actor.is_active, TRUE) = TRUE
     ) THEN
    v_reasons := array_append(v_reasons, 'Approver is not an active member of the approval business');
  ELSE
    SELECT * INTO v_auth
    FROM public.can_approve(p_business_id, p_approver_id, p_entity_type, COALESCE(p_amount, 0));
    IF FOUND AND COALESCE(v_auth.can, FALSE) THEN
      v_auth_ok := TRUE;
      v_authority_reason := COALESCE(v_auth.reason, 'Approval authority verified');
    ELSE
      v_authority_reason := COALESCE(v_auth.reason, 'Approval authority could not be verified');
      v_reasons := array_append(v_reasons, v_authority_reason);
    END IF;

    SELECT * INTO v_sod
    FROM public.check_separation_of_duties(p_business_id, p_approver_id, p_entity_type, p_entity_id, 'approve');
    IF FOUND AND COALESCE(v_sod.allowed, FALSE) THEN
      v_sod_ok := TRUE;
      v_sod_reason := COALESCE(v_sod.violated_rule, 'Separation of duties verified');
    ELSE
      v_sod_reason := COALESCE(v_sod.violated_rule, 'Separation-of-duties context could not be verified');
      v_reasons := array_append(v_reasons, v_sod_reason);
    END IF;
  END IF;

  SELECT a.id INTO v_approval_id
  FROM public.approvals a
  WHERE a.business_id = p_business_id
    AND a.entity_type = p_entity_type
    AND a.entity_id = p_entity_id
    AND a.status = 'pending'
  ORDER BY a.created_at DESC
  LIMIT 1;

  INSERT INTO public.approval_enforcement_logs (
    business_id, approval_id, approver_id, entity_type, entity_id, amount,
    authority_ok, authority_reason, separation_of_duties_ok, separation_of_duties_reason,
    allowed, blocked_reasons
  ) VALUES (
    p_business_id, v_approval_id, p_approver_id, p_entity_type, p_entity_id, p_amount,
    v_auth_ok, v_authority_reason, v_sod_ok, v_sod_reason,
    (v_auth_ok AND v_sod_ok), v_reasons
  );

  IF p_blocking AND NOT (v_auth_ok AND v_sod_ok) THEN
    RAISE EXCEPTION 'Approval blocked: %', array_to_string(v_reasons, '; ');
  END IF;

  RETURN QUERY SELECT (v_auth_ok AND v_sod_ok), v_reasons, v_authority_reason, v_sod_reason;
END;
$$;

REVOKE ALL ON FUNCTION public.enforce_approval(UUID, UUID, TEXT, UUID, NUMERIC, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_approval(UUID, UUID, TEXT, UUID, NUMERIC, BOOLEAN) TO service_role;
