-- Enforce the announcement-management role boundary in PostgreSQL.
--
-- The legacy policy created by 033_process_workflow_hr.sql granted FOR ALL to
-- every member of a business. PostgreSQL combines permissive policies with OR,
-- so the later admin-only policies in 039_operations_backbone.sql did not
-- restrict that older policy. The author-update policy also allowed non-admin
-- authors to edit management-controlled announcement fields.
--
-- The UI is not an authorization boundary. Keep business-member reads, but
-- require an active owner/admin membership for every announcement write.

CREATE OR REPLACE FUNCTION public.can_manage_announcements(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
  SELECT EXISTS (
    SELECT 1
      FROM public.staff s
     WHERE s.user_id = (SELECT auth.uid())
       AND s.business_id = p_business_id
       AND s.role IN ('owner', 'admin')
       AND COALESCE(s.is_active, s.active, true)
       AND COALESCE(s.active, s.is_active, true)
  );
$function$;

REVOKE ALL ON FUNCTION public.can_manage_announcements(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_manage_announcements(uuid) TO authenticated;

-- Remove the broad legacy FOR ALL policy and the author-only update policy.
DROP POLICY IF EXISTS "Staff access announcements" ON public.announcements;
DROP POLICY IF EXISTS "Authors can update own announcements" ON public.announcements;
DROP POLICY IF EXISTS "Staff can create announcements" ON public.announcements;
DROP POLICY IF EXISTS "Admins can manage all announcements" ON public.announcements;

-- Same-business reads remain available through the existing
-- "Staff can view announcements" SELECT policy.
CREATE POLICY announcements_owner_admin_insert
  ON public.announcements
  FOR INSERT TO authenticated
  WITH CHECK (public.can_manage_announcements(business_id));

CREATE POLICY announcements_owner_admin_update
  ON public.announcements
  FOR UPDATE TO authenticated
  USING (public.can_manage_announcements(business_id))
  WITH CHECK (public.can_manage_announcements(business_id));

CREATE POLICY announcements_owner_admin_delete
  ON public.announcements
  FOR DELETE TO authenticated
  USING (public.can_manage_announcements(business_id));

-- Verify the broad legacy write paths are gone and all three write operations
-- have an owner/admin policy before this migration can complete.
DO $verify$
DECLARE
  v_count integer;
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public'
       AND tablename = 'announcements'
       AND policyname IN (
         'Staff access announcements',
         'Authors can update own announcements',
         'Staff can create announcements',
         'Admins can manage all announcements'
       )
  ) THEN
    RAISE EXCEPTION 'legacy announcement write policy remains';
  END IF;

  SELECT count(*) INTO v_count
    FROM pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'announcements'
     AND policyname IN (
       'announcements_owner_admin_insert',
       'announcements_owner_admin_update',
       'announcements_owner_admin_delete'
     );
  IF v_count <> 3 THEN
    RAISE EXCEPTION 'expected three owner/admin announcement write policies, found %', v_count;
  END IF;
END
$verify$;
