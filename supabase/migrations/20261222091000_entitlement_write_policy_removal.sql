-- Latent hazard, larger than first recorded.
--
-- 20261003000004 revoked DML from authenticated, which made
-- business_entitlements read-only in practice. That grant was the ONLY thing
-- stopping writes: the table still carried TWO write policies, both scoped to
-- PUBLIC (i.e. every role, not just owner/admin):
--
--   "Admins can manage business entitlements"   ALL     public
--   "Business members can update entitlements"  UPDATE  public
--
-- Any future re-grant, or any blanket GRANT migration, would have re-armed
-- customer writes on a table that represents paid commercial state.
--
-- Remove every write policy so the boundary does not depend on the grant.
-- Reads are retained and asserted.
DO $drop$
DECLARE r record;
BEGIN
  FOR r IN SELECT policyname FROM pg_policies
            WHERE schemaname = 'public'
              AND tablename = 'business_entitlements'
              AND cmd IN ('ALL', 'INSERT', 'UPDATE', 'DELETE')
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.business_entitlements', r.policyname);
    RAISE NOTICE 'dropped write policy: %', r.policyname;
  END LOOP;
END $drop$;

DO $guard$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public'
       AND tablename = 'business_entitlements'
       AND cmd IN ('ALL', 'INSERT', 'UPDATE', 'DELETE')
  ) THEN
    RAISE EXCEPTION 'a write policy still exists on business_entitlements';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public'
       AND tablename = 'business_entitlements'
       AND cmd = 'SELECT'
  ) THEN
    RAISE EXCEPTION 'the read policy on business_entitlements is missing';
  END IF;
  RAISE NOTICE 'ok: every entitlement write policy removed; read policies retained';
END $guard$;
