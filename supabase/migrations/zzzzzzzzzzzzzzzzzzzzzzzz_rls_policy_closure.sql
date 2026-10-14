-- ===========================================================================
-- RLS-with-no-policy closure: tables and views that deny or bypass the boundary.
--
-- ============================ ROOT CAUSE ============================
-- Several tables have `ENABLE ROW LEVEL SECURITY` in their creating migration
-- but the matching `CREATE POLICY` block was never written, or was written for a
-- different table. The creating migration then moved on. RLS on with no policy
-- is a deny-all: even the legitimate member is refused.
--
--   039_operations_backbone.sql:942   ALTER TABLE approval_actions ENABLE ROW LEVEL SECURITY;
--                                     ... the policies at 1078+ are ON approvals, not
--                                     approval_actions. No policy for approval_actions exists
--                                     anywhere in the repository.
--   017_requisitions_approvals.sql:172 ALTER TABLE approval_levels ENABLE ROW LEVEL SECURITY;
--                                      the "Categories/Requisitions/Decisions" policies that
--                                      follow cover other tables.
--   037_analytics_events_system.sql:485 ENABLE ROW LEVEL SECURITY for user_activity_daily and
--                                       feature_adoption; the SELECT policies that follow cover
--                                       analytics_events, user_engagement, user_learning,
--                                       user_achievements and analytics_summary instead.
--
-- Separately, one view was created without `security_invoker`:
--
--   054_maintenance_unification.sql:87  CREATE VIEW unified_maintenance
--
-- A view without `security_invoker` runs with its owner's rights (here
-- `postgres`), so RLS on the base tables does not apply to it.
--
-- =========================== THE IMPACT ===========================
-- Confirmed on the migrated schema:
--
--   1. approval_actions denies EVERY client write, so the approval journey is
--      unusable. `src/pages/Approvals.tsx:91` inserts the decision row before
--      flipping `approvals.status`, and the write is refused:
--
--        authenticated member INSERT INTO approval_actions
--          -> ERROR: new row violates row-level security policy
--
--      On approve the insert throws before the status update, so nothing is
--      recorded. On reject the status flips but the audit row is lost and the
--      operator sees "the audit trail could not be saved".
--
--   2. The `approvals` SELECT policy at 039:1078 grants visibility to
--      requesters, approvers and admins, but its approver branch reads
--      `approval_actions`, which is invisible under the missing policy. So an
--      approver cannot even see the approvals assigned to them.
--
--   3. unified_maintenance leaks across tenants. Confirmed with an authenticated
--      caller holding no membership in the owning business:
--
--        SELECT count(*) FROM maintenance_records WHERE title='SECRET-MAINT'
--          -> 0     (base-table RLS applies)
--        SELECT count(*) FROM unified_maintenance WHERE title='SECRET-MAINT'
--          -> 1     (owner-rights view bypasses it)
--
--      No client code reads this view, so the leak is latent rather than active,
--      but the view is granted to `authenticated` and must not stay open.
--
--   4. user_activity_daily and feature_adoption are deny-all, so the admin
--      analytics read in `src/lib/eventTracker.ts:732` silently returns nothing
--      and `getAdminAnalytics()` degrades to its catch branch.
--
-- =========================== THE FIX ===========================
-- Ordering: this file carries the longest z-prefix in the tree (24 characters),
-- so it applies after every table-creating migration and after the earlier
-- closure passes. Where a policy must consult another RLS-protected table, it
-- does so through a SECURITY DEFINER helper: a policy on `approval_actions`
-- that referenced `approvals` directly would recurse, because the `approvals`
-- SELECT policy already reads `approval_actions` (proved below). The helper
-- runs with definer rights, so the inner reads bypass RLS and the cycle
-- terminates.
--
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 1. Helpers. Both SECURITY DEFINER so a policy can consult another
--    RLS-protected table without re-entering the policy chain.
-- ---------------------------------------------------------------------------

-- The approvals the caller may see, mirroring the `approvals` SELECT policy at
-- 039_operations_backbone.sql:1078 exactly (requester OR approver OR admin).
-- Deliberately NOT widened to all business members: approval_actions SELECT
-- visibility must not exceed approvals SELECT visibility.
CREATE OR REPLACE FUNCTION public.current_visible_approval_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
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
        );
$$;

-- Whether the caller may record an action on an approval: the approval must
-- belong to one of the caller's businesses, and when the caller states which
-- staff member they are acting as, it must be themselves. The second clause is
-- what stops a member from forging `approver_id` and then driving the approval
-- through the `enforce_approval_on_status_change` trigger using someone else's
-- authority.
CREATE OR REPLACE FUNCTION public.can_act_on_approval(p_approval_id uuid, p_as_staff_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
  SELECT EXISTS (
           SELECT 1 FROM public.approvals a
           WHERE a.id = p_approval_id
             AND a.business_id IN (
                   SELECT cs.business_id FROM public.get_current_staff() cs
                 )
         )
     AND (
           p_as_staff_id IS NULL
           OR p_as_staff_id IN (SELECT cs.id FROM public.get_current_staff() cs)
         );
$$;

REVOKE ALL ON FUNCTION public.current_visible_approval_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_act_on_approval(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_visible_approval_ids() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.can_act_on_approval(uuid, uuid) TO authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2. approval_actions: RLS was on with no policy at all.
-- ---------------------------------------------------------------------------
ALTER TABLE public.approval_actions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "approval_actions_select_visible" ON public.approval_actions;
CREATE POLICY "approval_actions_select_visible"
  ON public.approval_actions FOR SELECT
  USING (approval_id IN (SELECT public.current_visible_approval_ids()));

DROP POLICY IF EXISTS "approval_actions_insert_own" ON public.approval_actions;
CREATE POLICY "approval_actions_insert_own"
  ON public.approval_actions FOR INSERT
  WITH CHECK (public.can_act_on_approval(approval_id, approver_id));

DROP POLICY IF EXISTS "approval_actions_update_own" ON public.approval_actions;
CREATE POLICY "approval_actions_update_own"
  ON public.approval_actions FOR UPDATE
  USING (public.can_act_on_approval(approval_id, approver_id))
  WITH CHECK (public.can_act_on_approval(approval_id, approver_id));

-- No DELETE policy: these rows are the approval audit trail. The FK
-- `approval_actions.approval_id REFERENCES approvals(id) ON DELETE CASCADE`
-- still lets a permitted parent delete cascade them.

-- ---------------------------------------------------------------------------
-- 3. approval_levels: RLS was on with no policy at all.
--    Configuration read by every member, editable by owner/admin.
-- ---------------------------------------------------------------------------
ALTER TABLE public.approval_levels ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "approval_levels_select_member" ON public.approval_levels;
CREATE POLICY "approval_levels_select_member"
  ON public.approval_levels FOR SELECT
  USING (business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs));

DROP POLICY IF EXISTS "approval_levels_manage_admin" ON public.approval_levels;
CREATE POLICY "approval_levels_manage_admin"
  ON public.approval_levels FOR ALL
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- ---------------------------------------------------------------------------
-- 4. user_activity_daily: RLS was on with no policy at all.
--    Read by the admin analytics surface; written only by the SECURITY DEFINER
--    `update_user_engagement` -> `update_daily_activity` chain, so no client
--    write policy is granted.
-- ---------------------------------------------------------------------------
ALTER TABLE public.user_activity_daily ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_activity_daily_select_own" ON public.user_activity_daily;
CREATE POLICY "user_activity_daily_select_own"
  ON public.user_activity_daily FOR SELECT
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "user_activity_daily_select_admin" ON public.user_activity_daily;
CREATE POLICY "user_activity_daily_select_admin"
  ON public.user_activity_daily FOR SELECT
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- ---------------------------------------------------------------------------
-- 5. feature_adoption: RLS was on with no policy at all.
--    Derived platform metric, admin-readable, server-written.
-- ---------------------------------------------------------------------------
ALTER TABLE public.feature_adoption ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "feature_adoption_select_admin" ON public.feature_adoption;
CREATE POLICY "feature_adoption_select_admin"
  ON public.feature_adoption FOR SELECT
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- ---------------------------------------------------------------------------
-- 6. unified_maintenance: a view without `security_invoker`, so it ran with the
--    owner's rights and bypassed RLS on maintenance_records and
--    maintenance_requests. No client code reads it, so switching it to
--    invoker rights closes the hole without changing any product behaviour.
-- ---------------------------------------------------------------------------
ALTER VIEW public.unified_maintenance SET (security_invoker = true);

-- ---------------------------------------------------------------------------
-- 7. Assert the repair held.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  t text;
BEGIN
  -- Every table that previously had RLS on with no policy must now carry one.
  FOREACH t IN ARRAY ARRAY[
    'approval_actions',
    'approval_levels',
    'user_activity_daily',
    'feature_adoption'
  ] LOOP
    IF NOT (SELECT relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE n.nspname = 'public' AND c.relname = t AND c.relkind = 'r') THEN
      RAISE EXCEPTION 'rls policy closure failed: % has RLS disabled', t;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = t) THEN
      RAISE EXCEPTION 'rls policy closure failed: % still has RLS but no policy', t;
    END IF;
  END LOOP;

  -- No public view may run with owner rights.
  IF EXISTS (
    SELECT 1 FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relkind = 'v'
      AND COALESCE((SELECT option_value FROM pg_options_to_table(c.reloptions)
                    WHERE option_name = 'security_invoker'), 'false') <> 'true'
  ) THEN
    RAISE EXCEPTION 'rls policy closure failed: a public view still runs with owner rights';
  END IF;

  RAISE NOTICE 'rls policy closure: all assertions passed';
END $$;
