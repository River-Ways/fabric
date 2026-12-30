-- Ensure the owner-only subscription RPC has an explicit, safe
-- SECURITY DEFINER search_path. Its implementation is defined in the earlier
-- role-authorization closure; ALTER FUNCTION preserves that body and ACL.
ALTER FUNCTION public.cancel_subscription(uuid, boolean)
  SET search_path = public, extensions, auth, pg_temp;

DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc p
    CROSS JOIN LATERAL unnest(p.proconfig) AS setting
    WHERE p.oid = 'public.cancel_subscription(uuid,boolean)'::regprocedure
      AND setting LIKE 'search_path=public%'
  ) THEN
    RAISE EXCEPTION 'cancel_subscription SECURITY DEFINER search_path is not pinned';
  END IF;
END;
$verify$;
