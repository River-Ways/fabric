-- Replay-safe restoration of the critical tenant RLS boundary.
--
-- 041_business_insert_policy.sql installs permissive USING (true) policies.
-- 074_critical_rls_fix.sql removes them, but its CREATE POLICY statements
-- abort on replay when an earlier invocation already created a policy.
-- This forward-only migration is deliberately placed immediately after 075
-- so both a fresh apply and a replay converge before later migrations run.
--
-- Do not apply this migration to production without the separate release
-- authorization and verified backup/rollback plan.

BEGIN;

ALTER TABLE public.businesses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_branding ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_xp ENABLE ROW LEVEL SECURITY;

-- Remove the known cross-tenant permissive policies from migration 041.
DROP POLICY IF EXISTS "Allow all on businesses" ON public.businesses;
DROP POLICY IF EXISTS "Allow all on staff" ON public.staff;
DROP POLICY IF EXISTS "Allow all on branding" ON public.business_branding;
DROP POLICY IF EXISTS "Allow all on user_xp" ON public.user_xp;

-- Recreate the canonical policies from 074 deterministically. Dropping the
-- exact names first makes this safe when 074 succeeded on a previous pass.
DROP POLICY IF EXISTS "businesses_own_select" ON public.businesses;
DROP POLICY IF EXISTS "businesses_own_update" ON public.businesses;
CREATE POLICY "businesses_own_select"
  ON public.businesses FOR SELECT
  USING (id IN (SELECT business_id FROM public.get_current_staff()));
CREATE POLICY "businesses_own_update"
  ON public.businesses FOR UPDATE
  USING (id IN (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (id IN (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS "staff_business_select" ON public.staff;
DROP POLICY IF EXISTS "staff_self_update" ON public.staff;
DROP POLICY IF EXISTS "staff_admin_manage" ON public.staff;
CREATE POLICY "staff_business_select"
  ON public.staff FOR SELECT
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()));
CREATE POLICY "staff_self_update"
  ON public.staff FOR UPDATE
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());
CREATE POLICY "staff_admin_manage"
  ON public.staff FOR ALL
  USING (
    business_id IN (
      SELECT business_id FROM public.get_current_staff()
      WHERE role IN ('owner', 'admin')
    )
  )
  WITH CHECK (
    business_id IN (
      SELECT business_id FROM public.get_current_staff()
      WHERE role IN ('owner', 'admin')
    )
  );

DROP POLICY IF EXISTS "branding_business_select" ON public.business_branding;
DROP POLICY IF EXISTS "branding_business_update" ON public.business_branding;
DROP POLICY IF EXISTS "branding_business_insert" ON public.business_branding;
CREATE POLICY "branding_business_select"
  ON public.business_branding FOR SELECT
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()));
CREATE POLICY "branding_business_update"
  ON public.business_branding FOR UPDATE
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()));
CREATE POLICY "branding_business_insert"
  ON public.business_branding FOR INSERT
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS "user_xp_own_select" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_insert" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_update" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_delete" ON public.user_xp;
CREATE POLICY "user_xp_own_select"
  ON public.user_xp FOR SELECT
  USING (user_id = auth.uid());
CREATE POLICY "user_xp_own_insert"
  ON public.user_xp FOR INSERT
  WITH CHECK (user_id = auth.uid());
CREATE POLICY "user_xp_own_update"
  ON public.user_xp FOR UPDATE
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());
CREATE POLICY "user_xp_own_delete"
  ON public.user_xp FOR DELETE
  USING (user_id = auth.uid());

-- 041 granted ALL to anon. RLS alone is not a substitute for removing
-- unnecessary table privileges from the anonymous API role.
REVOKE ALL ON TABLE public.businesses, public.staff,
  public.business_branding, public.user_xp FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.businesses, public.staff,
  public.business_branding, public.user_xp TO authenticated;

COMMIT;
