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
