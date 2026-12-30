-- Resolve approval authority from the business that owns the target row.
--
-- approve_leave_request() and approve_expense_claim() already compared the
-- target employee's business with the actor's selected business, preventing a
-- cross-tenant write. However, both selected the actor with LIMIT 1 before
-- resolving the target. Multi-business approvers with different roles could
-- therefore be denied a valid approval in the business where they hold the
-- required role. This replacement derives the target business first and
-- requires exactly one active actor membership there.

BEGIN;

CREATE OR REPLACE FUNCTION public.approve_leave_request(
  p_request_id uuid,
  p_approved_by uuid,
  p_comments text DEFAULT NULL
) RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
BEGIN
  SELECT lr.business_id, lr.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.leave_requests lr
  LEFT JOIN public.staff s ON s.id = lr.staff_id
  WHERE lr.id = p_request_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Leave request is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests lr
  WHERE lr.id = p_request_id
    AND COALESCE(lr.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_request.staff_id
      AND s.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.leave_requests
  SET status = 'approved',
      approved_by = v_actor.id,
      approved_at = now(),
      rejection_reason = p_comments,
      updated_at = now()
  WHERE id = p_request_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  UPDATE public.leave_balances
  SET used_days = used_days + v_request.total_days,
      pending_days = greatest(pending_days - v_request.total_days, 0),
      updated_at = now()
  WHERE staff_id = v_request.staff_id
    AND leave_type_id = v_request.leave_type_id;

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.approve_expense_claim(
  p_claim_id uuid,
  p_approved_by uuid,
  p_comments text DEFAULT NULL
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
BEGIN
  SELECT ec.business_id, ec.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.expense_claims ec
  LEFT JOIN public.staff s ON s.id = ec.staff_id
  WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Expense claim is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
    AND COALESCE(ec.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_claim.id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.staff s
       WHERE s.id = v_claim.staff_id
         AND s.business_id = v_target_business_id
     ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.expense_claims
  SET status = 'approved',
      approved_by = v_actor.id,
      approved_at = now(),
      approver_comments = p_comments,
      updated_at = now()
  WHERE id = p_claim_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$function$;

-- These approval RPCs are authenticated staff actions, not anonymous entry points.
REVOKE ALL ON FUNCTION public.approve_leave_request(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_leave_request(uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_leave_request(uuid,uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.approve_expense_claim(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_expense_claim(uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_expense_claim(uuid,uuid,text) TO service_role;

DO $verify$
DECLARE
  v_leave text;
  v_expense text;
  v_leave_config text[];
  v_expense_config text[];
BEGIN
  SELECT pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure)
    INTO v_leave;
  SELECT pg_get_functiondef('public.approve_expense_claim(uuid,uuid,text)'::regprocedure)
    INTO v_expense;
  SELECT p.proconfig INTO v_leave_config
  FROM pg_proc p WHERE p.oid = 'public.approve_leave_request(uuid,uuid,text)'::regprocedure;
  SELECT p.proconfig INTO v_expense_config
  FROM pg_proc p WHERE p.oid = 'public.approve_expense_claim(uuid,uuid,text)'::regprocedure;

  IF position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_leave)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_leave)) = 0
     OR position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_expense)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_expense)) = 0
     OR v_leave_config IS NULL OR NOT ('search_path=""' = ANY(v_leave_config))
     OR v_expense_config IS NULL OR NOT ('search_path=""' = ANY(v_expense_config)) THEN
    RAISE EXCEPTION 'approval actor resolution is not target-business scoped';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.approve_expense_claim(uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.approve_expense_claim(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.approve_expense_claim(uuid,uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'approval RPC execute grants do not match authenticated-only access';
  END IF;
END
$verify$;

COMMIT;
