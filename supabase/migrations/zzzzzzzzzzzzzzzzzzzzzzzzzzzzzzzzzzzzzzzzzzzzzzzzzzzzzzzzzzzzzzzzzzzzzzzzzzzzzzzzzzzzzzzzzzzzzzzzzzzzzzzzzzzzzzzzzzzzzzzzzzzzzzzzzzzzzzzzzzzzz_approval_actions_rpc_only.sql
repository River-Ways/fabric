-- Approval decisions are written only through the authenticated atomic RPC.
-- Direct table writes let a same-business member forge audit actions and may
-- grant visibility to approval requests through the prior-approver SELECT path.
BEGIN;

-- Keep audit history readable by authenticated members who pass RLS, but make
-- it appendable only by the SECURITY DEFINER decision boundary (and trusted
-- database/service callers). The RPC resolves the actor from auth.uid(), checks
-- authority and separation of duties, and commits the action with the status.
REVOKE ALL ON TABLE public.approval_actions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.approval_actions TO authenticated;

DROP POLICY IF EXISTS "approval_actions_insert_own" ON public.approval_actions;
DROP POLICY IF EXISTS "approval_actions_update_own" ON public.approval_actions;

DO $verify$
BEGIN
  IF has_table_privilege('authenticated', 'public.approval_actions', 'INSERT')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'DELETE')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'TRUNCATE') THEN
    RAISE EXCEPTION 'authenticated must not mutate approval_actions directly';
  END IF;

  IF has_table_privilege('authenticated', 'public.approval_actions', 'SELECT') IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'authenticated must retain RLS-filtered approval_actions read access';
  END IF;

  IF has_table_privilege('anon', 'public.approval_actions', 'SELECT')
     OR has_table_privilege('anon', 'public.approval_actions', 'INSERT')
     OR has_table_privilege('anon', 'public.approval_actions', 'UPDATE')
     OR has_table_privilege('anon', 'public.approval_actions', 'DELETE') THEN
    RAISE EXCEPTION 'anon must not access approval_actions';
  END IF;

  IF has_function_privilege('authenticated', 'public.decide_approval(uuid,text,text)', 'EXECUTE') IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'authenticated must retain the atomic approval decision RPC';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'approval_actions'
      AND cmd IN ('INSERT', 'UPDATE', 'ALL')
  ) THEN
    RAISE EXCEPTION 'approval_actions must not expose a client write policy';
  END IF;
END;
$verify$;

COMMIT;
