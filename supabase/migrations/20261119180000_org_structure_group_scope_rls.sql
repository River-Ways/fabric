-- Extend organization structure reads and administration to group owners/admins.
-- Existing direct business member policies remain the authority for normal staff.
-- Group write policies are limited to organization-scope roles.

DROP POLICY IF EXISTS departments_select_accessible_business ON public.departments;
CREATE POLICY departments_select_accessible_business ON public.departments
  FOR SELECT TO authenticated
  USING (public.is_business_member(business_id));

DROP POLICY IF EXISTS departments_manage_group_scope ON public.departments;
CREATE POLICY departments_manage_group_scope ON public.departments
  FOR ALL TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = departments.business_id
      AND ab.access_reason = 'organization_scope'
      AND ab.access_role IN ('group_owner', 'group_admin')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = departments.business_id
      AND ab.access_reason = 'organization_scope'
      AND ab.access_role IN ('group_owner', 'group_admin')
  ));

DROP POLICY IF EXISTS teams_select_accessible_business ON public.teams;
CREATE POLICY teams_select_accessible_business ON public.teams
  FOR SELECT TO authenticated
  USING (public.is_business_member(business_id));

DROP POLICY IF EXISTS teams_manage_group_scope ON public.teams;
CREATE POLICY teams_manage_group_scope ON public.teams
  FOR ALL TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = teams.business_id
      AND ab.access_reason = 'organization_scope'
      AND ab.access_role IN ('group_owner', 'group_admin')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = teams.business_id
      AND ab.access_reason = 'organization_scope'
      AND ab.access_role IN ('group_owner', 'group_admin')
  ));

-- Organization needs the assignment projection to build team/department rosters.
-- Writes remain RPC-only through replace_team_members.
DROP POLICY IF EXISTS staff_assignments_select_accessible_business ON public.staff_assignments;
CREATE POLICY staff_assignments_select_accessible_business ON public.staff_assignments
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = staff_assignments.business_id
      AND ab.access_reason = 'organization_scope'
      AND ab.access_role IN ('group_owner', 'group_admin')
  ));

-- The existing column-level staff privacy grants remain in force; this adds only
-- row scope for accessible businesses and does not grant private HR columns.
DROP POLICY IF EXISTS staff_select_accessible_business ON public.staff;
CREATE POLICY staff_select_accessible_business ON public.staff
  FOR SELECT TO authenticated
  USING (public.is_business_member(business_id));
