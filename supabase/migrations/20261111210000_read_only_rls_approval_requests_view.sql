-- The compatibility view must execute under the caller's privileges so the
-- approvals RLS policy is applied. The old SECURITY DEFINER INSTEAD OF UPDATE
-- trigger bypassed the base-table write revokes and allowed status changes
-- without the atomic decision RPC.

CREATE OR REPLACE VIEW public.approval_requests
WITH (security_invoker = TRUE, security_barrier = TRUE)
AS
SELECT
  a.id,
  a.business_id,
  a.status,
  a.current_step AS current_level,
  a.total_steps,
  a.amount,
  a.entity_type AS type,
  COALESCE(a.description, a.entity_type) AS entity_name,
  a.entity_id,
  a.requester_id,
  s.full_name AS requester,
  a.created_at,
  a.updated_at
FROM public.approvals a
LEFT JOIN public.staff s ON s.id = a.requester_id;

DROP TRIGGER IF EXISTS approval_requests_update ON public.approval_requests;
DROP FUNCTION IF EXISTS public.approval_requests_update();

REVOKE INSERT, UPDATE, DELETE ON public.approval_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.approval_requests TO authenticated;
