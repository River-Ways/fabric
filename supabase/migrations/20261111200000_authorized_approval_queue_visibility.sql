-- Pending approval queues must be visible to the configured approver before
-- they have written an approval_actions row. The legacy policy only exposed
-- requesters, prior actors and owners/admins, hiding assigned approvers.
-- Visibility follows the same amount- and entity-scoped authority function
-- that the decision RPC uses; it does not grant decision permission by itself.

CREATE OR REPLACE FUNCTION public.current_visible_approval_ids()
RETURNS SETOF UUID
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
  SELECT a.id
  FROM public.approvals a
  WHERE EXISTS (
          SELECT 1 FROM public.staff requester
          WHERE requester.id = a.requester_id
            AND requester.user_id = auth.uid()
            AND requester.business_id = a.business_id
            AND COALESCE(requester.active, TRUE) = TRUE
            AND COALESCE(requester.is_active, TRUE) = TRUE
        )
     OR EXISTS (
          SELECT 1
          FROM public.approval_actions aa
          JOIN public.staff actor ON actor.id = aa.approver_id
          WHERE aa.approval_id = a.id
            AND actor.user_id = auth.uid()
            AND actor.business_id = a.business_id
            AND COALESCE(actor.active, TRUE) = TRUE
            AND COALESCE(actor.is_active, TRUE) = TRUE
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
           AND (authority.valid_until IS NULL OR authority.valid_until > NOW())
           AND (authority.approval_limit IS NULL OR COALESCE(a.amount, 0) <= authority.approval_limit)
          WHERE approver.user_id = auth.uid()
            AND approver.business_id = a.business_id
            AND COALESCE(approver.active, TRUE) = TRUE
            AND COALESCE(approver.is_active, TRUE) = TRUE
        )
     OR EXISTS (
          SELECT 1
          FROM public.staff approver
          JOIN public.authority_graph authority
            ON authority.business_id = a.business_id
           AND authority.delegate_to = approver.id
           AND authority.entity_type = a.entity_type
           AND authority.authority_type = 'approve'
           AND authority.delegation_active = TRUE
           AND authority.is_active = TRUE
           AND (authority.valid_until IS NULL OR authority.valid_until > NOW())
           AND (authority.approval_limit IS NULL OR COALESCE(a.amount, 0) <= authority.approval_limit)
          WHERE approver.user_id = auth.uid()
            AND approver.business_id = a.business_id
            AND COALESCE(approver.active, TRUE) = TRUE
            AND COALESCE(approver.is_active, TRUE) = TRUE
        )
     OR EXISTS (
          SELECT 1 FROM public.staff admin
          WHERE admin.user_id = auth.uid()
            AND admin.business_id = a.business_id
            AND admin.role IN ('owner', 'admin')
            AND COALESCE(admin.active, TRUE) = TRUE
            AND COALESCE(admin.is_active, TRUE) = TRUE
        );
$$;

REVOKE ALL ON FUNCTION public.current_visible_approval_ids() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_visible_approval_ids() TO authenticated, service_role;

DROP POLICY IF EXISTS "Staff can view approvals they're involved in" ON public.approvals;
CREATE POLICY approvals_select_authorized_queue
  ON public.approvals FOR SELECT
  USING (
    EXISTS (SELECT 1 FROM public.current_visible_approval_ids() AS visible(approval_id) WHERE visible.approval_id = approvals.id)
  );
