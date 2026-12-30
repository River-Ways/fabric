-- ============================================================================
-- Approval decision atomicity and authority closure.
--
-- The client previously called enforce_approval() directly even though its
-- EXECUTE privilege is intentionally restricted to service_role. It then wrote
-- approval_actions and approval_requests in separate requests, allowing an
-- audit row and the authoritative status to diverge.
--
-- This migration makes the authenticated decision a single database
-- transaction, derives the actor from auth.uid(), locks the approval row,
-- enforces authority + separation of duties, writes the audit row, and
-- advances the state atomically. Client roles become read-only on the
-- underlying approval objects.
-- ============================================================================

BEGIN;

-- Authorized approvers can see the approvals for which the authority graph
-- grants them decision authority. Preserve requester, prior approver and
-- owner/admin visibility.
CREATE OR REPLACE FUNCTION public.current_visible_approval_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $function$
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
          WHERE s.id = a.requester_id
            AND s.business_id IN (
                  SELECT cs.business_id FROM public.get_current_staff() cs
                  WHERE cs.role IN ('owner', 'admin')
                )
        )
     OR EXISTS (
          SELECT 1
          FROM public.get_current_staff() cs
          CROSS JOIN LATERAL public.can_approve(
            cs.business_id, cs.id, a.entity_type, COALESCE(a.amount, 0)
          ) authority
          WHERE cs.business_id = a.business_id
            AND authority.can
        );
$function$;

-- Keep the view and base-table read boundary aligned with the same helper.
DROP POLICY IF EXISTS "Staff can view approvals they're involved in" ON public.approvals;
DROP POLICY IF EXISTS "Staff can create approvals" ON public.approvals;
DROP POLICY IF EXISTS "Staff can update approvals they're involved in" ON public.approvals;
DROP POLICY IF EXISTS approvals_select_authorized ON public.approvals;
CREATE POLICY approvals_select_authorized
  ON public.approvals FOR SELECT TO authenticated
  USING (id IN (SELECT public.current_visible_approval_ids()));

-- Audit rows are written only by decide_approval(). The security-definer RPC
-- checks the authenticated actor and approval authority before inserting.
DROP POLICY IF EXISTS approval_actions_insert_own ON public.approval_actions;
DROP POLICY IF EXISTS approval_actions_update_own ON public.approval_actions;

-- The original property-sales policies used scalar subqueries against
-- get_current_staff(). That function returns every active business membership
-- for the user, so multi-business members could trigger "more than one row"
-- errors. Use membership sets, not an arbitrary single business.
DROP POLICY IF EXISTS sales_business_all ON public.property_sales;
DROP POLICY IF EXISTS sales_business_member_access ON public.property_sales;
CREATE POLICY sales_business_member_access
  ON public.property_sales FOR ALL TO authenticated
  USING (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
  ))
  WITH CHECK (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
  ));

DROP POLICY IF EXISTS commissions_business_all ON public.property_commissions;
DROP POLICY IF EXISTS commissions_business_member_access ON public.property_commissions;
CREATE POLICY commissions_business_member_access
  ON public.property_commissions FOR ALL TO authenticated
  USING (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
  ))
  WITH CHECK (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
  ));

-- Do not allow clients to bypass the atomic decision RPC with direct writes.
REVOKE ALL ON TABLE public.approvals FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.approval_actions FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.approval_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.approvals TO authenticated;
GRANT SELECT ON TABLE public.approval_actions TO authenticated;
GRANT SELECT ON TABLE public.approval_requests TO authenticated;

-- Views execute with the view owner's privileges by default. Force the
-- approval compatibility view to evaluate underlying grants and RLS as the
-- caller, so its SELECT path cannot bypass current_visible_approval_ids().
ALTER VIEW public.approval_requests SET (security_invoker = true);

CREATE OR REPLACE FUNCTION public.decide_approval(
  p_approval_id uuid,
  p_action text,
  p_comment text DEFAULT NULL
)
RETURNS TABLE (
  approval_id uuid,
  status text,
  current_level integer,
  total_steps integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $function$
DECLARE
  v_approval public.approvals%ROWTYPE;
  v_actor_id uuid;
  v_action text;
  v_can_approve boolean;
  v_authority_reason text;
  v_sod_allowed boolean;
  v_sod_reason text;
  v_current_step integer;
  v_total_steps integer;
  v_final_approval boolean;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required to decide an approval'
      USING ERRCODE = '42501';
  END IF;

  v_action := lower(btrim(COALESCE(p_action, '')));
  IF v_action NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Invalid approval action'
      USING ERRCODE = '22023';
  END IF;

  IF p_comment IS NOT NULL AND length(p_comment) > 2000 THEN
    RAISE EXCEPTION 'Approval comment exceeds 2000 characters'
      USING ERRCODE = '22001';
  END IF;

  SELECT a.*
    INTO v_approval
  FROM public.approvals a
  WHERE a.id = p_approval_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Approval not found'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_approval.status IS DISTINCT FROM 'pending' THEN
    RAISE EXCEPTION 'Approval is no longer pending'
      USING ERRCODE = '55000';
  END IF;

  SELECT cs.id
    INTO v_actor_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_approval.business_id
  LIMIT 1;

  IF v_actor_id IS NULL
     OR NOT public.can_act_on_approval(p_approval_id, v_actor_id) THEN
    RAISE EXCEPTION 'Not authorized to decide this business approval'
      USING ERRCODE = '42501';
  END IF;

  IF v_approval.requester_id = v_actor_id THEN
    RAISE EXCEPTION 'Requesters cannot decide their own approvals'
      USING ERRCODE = '42501';
  END IF;

  v_current_step := COALESCE(v_approval.current_step, 1);
  v_total_steps := COALESCE(v_approval.total_steps, 1);
  IF v_current_step < 1 OR v_total_steps < 1 OR v_current_step > v_total_steps THEN
    RAISE EXCEPTION 'Approval step configuration is invalid'
      USING ERRCODE = '23514';
  END IF;

  -- The actor must hold active approval authority for this business, entity
  -- type and amount. Authority is never inferred from a client-supplied role.
  SELECT ca.can, ca.reason
    INTO v_can_approve, v_authority_reason
  FROM public.can_approve(
    v_approval.business_id,
    v_actor_id,
    v_approval.entity_type,
    COALESCE(v_approval.amount, 0)
  ) ca;

  IF NOT COALESCE(v_can_approve, false) THEN
    RAISE EXCEPTION 'Approval blocked: %',
      COALESCE(v_authority_reason, 'no matching approval authority')
      USING ERRCODE = '42501';
  END IF;

  SELECT sod.allowed, sod.violated_rule
    INTO v_sod_allowed, v_sod_reason
  FROM public.check_separation_of_duties(
    v_approval.business_id,
    v_actor_id,
    v_approval.entity_type,
    v_approval.entity_id,
    v_action
  ) sod;

  IF NOT COALESCE(v_sod_allowed, false) THEN
    RAISE EXCEPTION 'Approval blocked by separation of duties: %',
      COALESCE(v_sod_reason, 'incompatible prior action')
      USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.approval_actions aa
    WHERE aa.approval_id = p_approval_id
      AND aa.approver_id = v_actor_id
      AND aa.action IN ('approve', 'reject')
  ) THEN
    RAISE EXCEPTION 'An approver cannot decide multiple steps of the same approval'
      USING ERRCODE = '42501';
  END IF;

  v_final_approval := v_action = 'approve' AND v_current_step >= v_total_steps;

  -- Intermediate approvals have no status transition for the database
  -- enforcement trigger to inspect, so run the same blocking gate here.
  -- Final approvals are checked by approvals_enforce_gate during the UPDATE.
  IF v_action = 'approve' AND NOT v_final_approval THEN
    PERFORM *
    FROM public.enforce_approval(
      v_approval.business_id,
      v_actor_id,
      v_approval.entity_type,
      v_approval.entity_id,
      COALESCE(v_approval.amount, 0),
      TRUE
    );
  END IF;

  INSERT INTO public.approval_actions (
    approval_id, step, approver_id, action, comment
  ) VALUES (
    p_approval_id, v_current_step, v_actor_id, v_action, NULLIF(btrim(p_comment), '')
  );

  UPDATE public.approvals a
  SET status = CASE
        WHEN v_action = 'reject' THEN 'rejected'
        WHEN v_final_approval THEN 'approved'
        ELSE 'pending'
      END,
      current_step = CASE
        WHEN v_action = 'approve' THEN v_current_step + 1
        ELSE v_current_step
      END,
      updated_at = now()
  WHERE a.id = p_approval_id
  RETURNING a.* INTO v_approval;

  -- Protocol initialization is part of the approval transaction. If it
  -- cannot be created, abort the decision so the audit row and status do not
  -- commit while the required action protocol is missing.
  IF v_action = 'approve' THEN
    PERFORM public.start_approval_protocol(
      v_approval.business_id, v_approval.id, v_actor_id
    );
  END IF;

  RETURN QUERY
  SELECT v_approval.id, v_approval.status, v_approval.current_step, v_approval.total_steps;
END;
$function$;

-- The protocol helper has no authenticated caller guard; keep it internal.
ALTER FUNCTION public.start_approval_protocol(uuid, uuid, uuid)
  SET search_path = public, extensions, auth, pg_temp;
REVOKE ALL ON FUNCTION public.start_approval_protocol(uuid, uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.start_approval_protocol(uuid, uuid, uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.create_property_commission_approval(
  p_commission_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $function$
DECLARE
  v_staff_id uuid;
  v_business_id uuid;
  v_commission public.property_commissions%ROWTYPE;
  v_approval_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required to submit a commission approval'
      USING ERRCODE = '42501';
  END IF;

  -- Resolve the actor against the commission's own tenant. A user may
  -- belong to more than one business; never choose an arbitrary staff row.
  SELECT pc
    INTO v_commission
  FROM public.property_commissions pc
  JOIN public.get_current_staff() cs
    ON cs.business_id = pc.business_id
  WHERE pc.id = p_commission_id
  FOR UPDATE OF pc;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Commission not found or caller is not a member of its business'
      USING ERRCODE = '42501';
  END IF;

  SELECT cs.id, cs.business_id
    INTO v_staff_id, v_business_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_commission.business_id
  ORDER BY cs.id
  LIMIT 1;

  IF v_staff_id IS NULL OR v_business_id IS NULL THEN
    RAISE EXCEPTION 'An active business membership is required'
      USING ERRCODE = '42501';
  END IF;

  IF v_commission.property_sale_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.property_sales ps
    WHERE ps.id = v_commission.property_sale_id
      AND ps.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Commission sale does not belong to the commission business'
      USING ERRCODE = '42501';
  END IF;

  IF v_commission.status <> 'pending_approval'
     OR v_commission.approval_id IS NOT NULL THEN
    RAISE EXCEPTION 'Commission is not eligible for a new approval request'
      USING ERRCODE = '55000';
  END IF;

  INSERT INTO public.approvals (
    business_id, entity_type, entity_id, requester_id,
    current_step, total_steps, status, amount, description
  ) VALUES (
    v_business_id, 'property_commission', v_commission.id, v_staff_id,
    1, 1, 'pending', v_commission.gross_amount,
    'Property commission ' || v_commission.id::text
  )
  RETURNING id INTO v_approval_id;

  UPDATE public.property_commissions
  SET approval_id = v_approval_id, updated_at = now()
  WHERE id = v_commission.id
    AND business_id = v_business_id
    AND approval_id IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Commission approval link could not be committed'
      USING ERRCODE = '40001';
  END IF;

  RETURN v_approval_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_property_commission_approval(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_property_commission_approval(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.decide_approval(uuid, text, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.decide_approval(uuid, text, text) TO authenticated;

COMMENT ON FUNCTION public.decide_approval(uuid, text, text) IS
  'Atomic, tenant-scoped approval decision. Derives actor from auth.uid(), locks the approval, enforces authority and separation of duties, writes approval_actions, and advances status in one transaction.';

DO $assert$
BEGIN
  IF NOT has_table_privilege('authenticated', 'public.approvals', 'SELECT')
     OR has_table_privilege('authenticated', 'public.approvals', 'INSERT')
     OR has_table_privilege('authenticated', 'public.approvals', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.approvals', 'DELETE') THEN
    RAISE EXCEPTION 'approval decision closure failed: authenticated approvals privileges are not read-only';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.approval_actions', 'SELECT')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'INSERT')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'DELETE') THEN
    RAISE EXCEPTION 'approval decision closure failed: authenticated approval_actions privileges are not read-only';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.approval_requests', 'SELECT')
     OR has_table_privilege('authenticated', 'public.approval_requests', 'UPDATE') THEN
    RAISE EXCEPTION 'approval decision closure failed: approval_requests view privileges are incorrect';
  END IF;
  IF has_function_privilege('authenticated', 'public.start_approval_protocol(uuid,uuid,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.decide_approval(uuid,text,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.create_property_commission_approval(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_property_commission_approval(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'approval decision closure failed: RPC execution grants are incorrect';
  END IF;
  IF COALESCE((SELECT 'security_invoker=true' = ANY(reloptions)
               FROM pg_class WHERE oid = 'public.approval_requests'::regclass), false) IS NOT TRUE THEN
    RAISE EXCEPTION 'approval decision closure failed: approval_requests view is not security-invoker';
  END IF;
END
$assert$;

COMMIT;
