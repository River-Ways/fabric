-- Keep the approval queue within the caller's row-level visibility.
-- security_barrier alone does not apply underlying-table RLS as the caller.
BEGIN;

CREATE OR REPLACE FUNCTION public.current_user_can_view_approval(p_approval_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $view_guard$
  SELECT EXISTS (
    SELECT 1
    FROM public.approvals a
    JOIN LATERAL public.get_current_staff() cs
      ON cs.business_id = a.business_id
    WHERE a.id = p_approval_id
      AND (
        cs.role IN ('owner', 'admin')
        OR EXISTS (
          SELECT 1
          FROM public.can_approve(
            a.business_id,
            cs.id,
            a.entity_type,
            COALESCE(a.amount, 0)
          ) authority
          WHERE authority.can IS TRUE
        )
      )
  );
$view_guard$;

REVOKE ALL ON FUNCTION public.current_user_can_view_approval(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_user_can_view_approval(uuid) TO authenticated, service_role;

-- Existing SELECT policies continue to expose requesters and prior approvers.
-- This additive policy exposes a pending request to a current authority holder
-- only when the same canonical can_approve contract would permit that actor.
DROP POLICY IF EXISTS "approvals_visible_to_active_authority_holders" ON public.approvals;
CREATE POLICY "approvals_visible_to_active_authority_holders"
  ON public.approvals
  FOR SELECT
  USING (public.current_user_can_view_approval(id));

-- Invoker security makes the approvals/staff RLS policies apply to the caller.
-- Preserve the barrier against unsafe predicate pushdown.
CREATE OR REPLACE VIEW public.approval_requests
WITH (security_barrier = true, security_invoker = true)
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

REVOKE ALL ON public.approval_requests FROM PUBLIC, anon;
GRANT SELECT ON public.approval_requests TO authenticated, service_role;

DO $verify$
DECLARE
  v_options text[];
BEGIN
  SELECT c.reloptions
    INTO v_options
    FROM pg_class c
   WHERE c.oid = 'public.approval_requests'::regclass;

  IF NOT (
    COALESCE(v_options, ARRAY[]::text[]) @> ARRAY['security_barrier=true', 'security_invoker=true']
  ) THEN
    RAISE EXCEPTION 'approval_requests must remain a security-barrier invoker view';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.approval_requests', 'SELECT')
     OR has_table_privilege('anon', 'public.approval_requests', 'SELECT') THEN
    RAISE EXCEPTION 'approval_requests SELECT grants are not least-privilege';
  END IF;

  IF NOT has_function_privilege(
    'authenticated',
    'public.current_user_can_view_approval(uuid)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'authenticated callers cannot evaluate the approval visibility policy';
  END IF;
END;
$verify$;

COMMIT;
