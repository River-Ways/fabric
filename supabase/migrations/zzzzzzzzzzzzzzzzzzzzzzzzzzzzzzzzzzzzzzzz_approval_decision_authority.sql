-- Approval decisions must be atomic and bound to the authenticated actor.
-- The legacy approval_requests view had an owner-rights INSTEAD OF UPDATE
-- trigger with no auth.uid() check. It allowed status changes outside the
-- approval_actions + enforcement path. The UI also called enforce_approval
-- directly even though that low-level SECURITY DEFINER function is revoked
-- from authenticated callers.
--
-- Replace both paths with one caller-bound decision RPC. The request row is
-- locked, the actor is resolved from the request's own business, the action is
-- recorded, and the state transition commits in one transaction.

CREATE OR REPLACE FUNCTION public.process_approval_decision(
  p_approval_id uuid,
  p_action text,
  p_comment text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $function$
DECLARE
  v_approval public.approvals%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_actor_count integer;
  v_new_status text;
  v_new_step integer;
  v_updated public.approvals%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_action IS NULL OR p_action NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Approval action must be approve or reject' USING ERRCODE = '22023';
  END IF;

  SELECT *
    INTO v_approval
  FROM public.approvals a
  WHERE a.id = p_approval_id
  FOR UPDATE;

  IF NOT FOUND OR v_approval.status IS DISTINCT FROM 'pending' THEN
    RAISE EXCEPTION 'Approval request is not pending' USING ERRCODE = '23514';
  END IF;

  IF v_approval.current_step IS NULL
     OR v_approval.total_steps IS NULL
     OR v_approval.current_step < 1
     OR v_approval.total_steps < v_approval.current_step THEN
    RAISE EXCEPTION 'Approval workflow step is invalid' USING ERRCODE = '23514';
  END IF;

  -- Resolve exactly one active direct staff identity in the request's own
  -- business. Never trust a client-supplied approver ID or default business.
  SELECT count(*)
    INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_approval.business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in the approval business' USING ERRCODE = '42501';
  END IF;

  SELECT *
    INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_approval.business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)
  FOR UPDATE;

  -- can_approve + separation-of-duties is the authority source. For the final
  -- approval step the existing BEFORE UPDATE trigger performs this exact
  -- blocking check after the action row is inserted; avoid duplicate logs.
  IF p_action = 'reject'
     OR v_approval.current_step < v_approval.total_steps THEN
    PERFORM *
    FROM public.enforce_approval(
      v_approval.business_id,
      v_actor.id,
      v_approval.entity_type,
      v_approval.entity_id,
      COALESCE(v_approval.amount, 0),
      TRUE
    );
  END IF;

  INSERT INTO public.approval_actions(
    approval_id, step, approver_id, action, comment
  )
  VALUES (
    v_approval.id,
    v_approval.current_step,
    v_actor.id,
    p_action,
    NULLIF(left(COALESCE(p_comment, ''), 2000), '')
  );

  IF p_action = 'approve' THEN
    v_new_step := v_approval.current_step + 1;
    v_new_status := CASE
      WHEN v_approval.current_step >= v_approval.total_steps THEN 'approved'
      ELSE 'pending'
    END;
  ELSE
    v_new_step := v_approval.current_step;
    v_new_status := 'rejected';
  END IF;

  UPDATE public.approvals
     SET status = v_new_status,
         current_step = v_new_step,
         updated_at = now()
   WHERE id = v_approval.id
     AND business_id = v_approval.business_id
     AND status = 'pending'
     AND current_step = v_approval.current_step
  RETURNING * INTO v_updated;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Approval request changed concurrently; refresh and retry'
      USING ERRCODE = '40001';
  END IF;

  -- Start the action protocol once, when the approval reaches its final state.
  -- Failure to create the optional protocol must not undo the valid decision.
  IF p_action = 'approve' AND v_new_status = 'approved' THEN
    BEGIN
      PERFORM public.start_approval_protocol(
        v_approval.business_id,
        v_approval.id,
        v_actor.id
      );
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'Approval protocol start failed for %: %', v_approval.id, SQLERRM;
    END;
  END IF;

  RETURN jsonb_build_object(
    'id', v_updated.id,
    'business_id', v_updated.business_id,
    'status', v_updated.status,
    'current_level', v_updated.current_step,
    'total_steps', v_updated.total_steps,
    'approver_id', v_actor.id,
    'action', p_action
  );
END;
$function$;

-- The view remains readable, but all writes must use the atomic decision RPC.
-- security_barrier alone does not make a view obey base-table RLS.
ALTER VIEW public.approval_requests
  SET (security_barrier = true, security_invoker = true);

-- Make pending approvals visible to the actual approvers configured in the
-- authority graph, not only to requesters, prior action-row approvers and
-- owner/admin roles. This keeps the queue usable without widening it to all
-- business staff.
-- Safe RLS predicate: derive the actor from auth.uid() instead of
-- accepting a caller-supplied staff ID.
CREATE OR REPLACE FUNCTION public.is_current_user_approver(
  p_business_id uuid,
  p_entity_type text,
  p_amount numeric DEFAULT 0
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $approver$
  SELECT count(*) = 1
     AND COALESCE(bool_or(
       EXISTS (
         SELECT 1
         FROM public.can_approve(
           p_business_id, s.id, p_entity_type, COALESCE(p_amount, 0)
         ) authority
         WHERE authority.can
       )
     ), false)
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
$approver$;

REVOKE ALL ON FUNCTION public.is_current_user_approver(uuid,text,numeric)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_current_user_approver(uuid,text,numeric)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.current_visible_approval_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $visible$
  SELECT a.id
  FROM public.approvals a
  WHERE a.requester_id IN (
          SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid()
        )
     OR EXISTS (
          SELECT 1 FROM public.approval_actions aa
          WHERE aa.approval_id = a.id
            AND aa.approver_id IN (
                  SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid()
                )
        )
     OR EXISTS (
          SELECT 1 FROM public.staff s
          WHERE s.user_id = auth.uid()
            AND s.business_id = a.business_id
            AND COALESCE(s.active, true)
            AND COALESCE(s.is_active, true)
            AND public.is_current_user_approver(
              a.business_id, a.entity_type, COALESCE(a.amount, 0)
            )
        )
     OR EXISTS (
          SELECT 1 FROM public.staff s
          WHERE s.id = a.requester_id
            AND s.business_id IN (
                  SELECT cs.business_id FROM public.get_current_staff() cs
                  WHERE cs.role IN ('owner', 'admin')
                )
        );
$visible$;
REVOKE ALL ON FUNCTION public.current_visible_approval_ids() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_visible_approval_ids() TO authenticated;

DROP POLICY IF EXISTS "Staff can view approvals they're involved in" ON public.approvals;
CREATE POLICY "Staff can view approvals they're involved in"
  ON public.approvals FOR SELECT
  USING (
    requester_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.approval_actions aa
      WHERE aa.approval_id = approvals.id
        AND aa.approver_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid())
    )
    OR EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = approvals.business_id
        AND COALESCE(s.active, true)
        AND COALESCE(s.is_active, true)
        AND public.is_current_user_approver(
          approvals.business_id, approvals.entity_type, COALESCE(approvals.amount, 0)
        )
    )
    OR EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = approvals.requester_id
        AND s.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role IN ('owner', 'admin')
        )
    )
  );

-- Decision writes are available only through process_approval_decision().
-- The SECURITY DEFINER RPC performs the same actor/business checks itself.
REVOKE UPDATE ON public.approvals FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.approval_actions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.approvals, public.approval_actions TO authenticated;
GRANT UPDATE ON public.approvals TO service_role;
GRANT INSERT, UPDATE, DELETE ON public.approval_actions TO service_role;

DROP TRIGGER IF EXISTS approval_requests_update ON public.approval_requests;
DROP FUNCTION IF EXISTS public.approval_requests_update();

REVOKE INSERT, UPDATE, DELETE ON public.approval_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.approval_requests TO authenticated;

-- Low-level enforcement/protocol helpers are internal. The new RPC calls them
-- as its SECURITY DEFINER owner after resolving the real caller identity.
REVOKE ALL ON FUNCTION public.enforce_approval(uuid,uuid,text,uuid,numeric,boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_approval(uuid,uuid,text,uuid,numeric,boolean)
  TO service_role;

REVOKE ALL ON FUNCTION public.start_approval_protocol(uuid,uuid,uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.start_approval_protocol(uuid,uuid,uuid)
  TO service_role;

REVOKE ALL ON FUNCTION public.process_approval_decision(uuid,text,text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.process_approval_decision(uuid,text,text)
  TO authenticated;

DO $verify$
DECLARE
  v_view_options text;
BEGIN
  SELECT array_to_string(c.reloptions, ',')
    INTO v_view_options
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relname = 'approval_requests' AND c.relkind = 'v';

  IF v_view_options IS NULL
     OR position('security_invoker=true' IN v_view_options) = 0 THEN
    RAISE EXCEPTION 'approval_requests must execute with invoker rights';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.approval_requests'::regclass
      AND tgname = 'approval_requests_update'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'legacy owner-rights approval_requests update trigger remains installed';
  END IF;

  IF has_table_privilege('authenticated', 'public.approvals', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'INSERT')
     OR has_function_privilege('authenticated',
       'public.enforce_approval(uuid,uuid,text,uuid,numeric,boolean)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.enforce_approval(uuid,uuid,text,uuid,numeric,boolean)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated',
       'public.process_approval_decision(uuid,text,text)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.process_approval_decision(uuid,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'approval decision function grants do not match caller-safe contract';
  END IF;
END
$verify$;

NOTIFY pgrst, 'reload schema';
