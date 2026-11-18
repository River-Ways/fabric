-- Keep the approval queue aligned with the exact-step decision gate.
-- A user with general authority must not be shown an action they cannot take yet.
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
    -- No matching rule means legacy authority-graph behavior. If a rule applies,
    -- only its configured current-step role/user appears in the actionable queue.
    AND NOT EXISTS (
      SELECT 1
      FROM public.approval_rules rule
      WHERE rule.business_id = a.business_id
        AND rule.type = a.entity_type
        AND rule.active = TRUE
        AND (rule.min_amount IS NULL OR COALESCE(a.amount, 0) >= rule.min_amount)
        AND (rule.max_amount IS NULL OR COALESCE(a.amount, 0) < rule.max_amount)
        -- Match the single highest-precedence rule used by decide_approval_request.
        -- Checking every overlapping rule would incorrectly hide valid approvers.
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
            CASE
              WHEN jsonb_typeof(rule.required_approvers) = 'array'
                THEN rule.required_approvers
              ELSE '[]'::jsonb
            END
          ) WITH ORDINALITY AS configured(approver, ordinal)
          WHERE CASE
            WHEN COALESCE(configured.approver->>'level', '') ~ '^[1-9][0-9]*$'
              THEN (configured.approver->>'level')::INTEGER
            ELSE configured.ordinal::INTEGER
          END = GREATEST(COALESCE(a.current_step, 1), 1)
            AND (
              NULLIF(configured.approver->>'role', '') IS NOT NULL
              OR NULLIF(configured.approver->>'user_id', '') IS NOT NULL
            )
            AND (
              NULLIF(configured.approver->>'role', '') IS NULL
              OR (configured.approver->>'role') IS NOT DISTINCT FROM actor.role
            )
            AND (
              NULLIF(configured.approver->>'user_id', '') IS NULL
              OR configured.approver->>'user_id' = actor.user_id::TEXT
            )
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
