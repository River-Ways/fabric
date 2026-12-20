-- Final ACL reconciliation for the deprecated leave balance mutator.
-- Historical migrations granted this SECURITY DEFINER RPC to authenticated.
-- Keep the fail-closed stub for compatibility, but ensure no client role can
-- invoke it after every legacy migration has been replayed.
BEGIN;

DO $$
BEGIN
  IF to_regprocedure('public.update_leave_balance(uuid,uuid,numeric,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.update_leave_balance(uuid,uuid,numeric,text) FROM PUBLIC;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
      REVOKE ALL ON FUNCTION public.update_leave_balance(uuid,uuid,numeric,text) FROM anon;
    END IF;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
      REVOKE ALL ON FUNCTION public.update_leave_balance(uuid,uuid,numeric,text) FROM authenticated;
    END IF;
  END IF;
END
$$;

COMMIT;
