-- Time entries are personal work records. The legacy 031 policy granted every
-- business member FOR ALL access, overriding the narrower self/manager policy
-- from 018 because permissive policies are OR-combined.
DROP POLICY IF EXISTS "Staff can access time entries" ON public.time_entries;
DROP POLICY IF EXISTS "Time entries manage" ON public.time_entries;

-- Staff may create only their own entries in their own active business.
CREATE POLICY time_entries_insert_own
  ON public.time_entries FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.id = time_entries.staff_id
      AND s.user_id = (SELECT auth.uid())
      AND s.business_id = time_entries.business_id
      AND s.is_active = true
  ));

-- Own entries remain editable; owner/admin/manager can manage entries in
-- their active business. Both old-row and new-row checks enforce tenant
-- integrity, including staff_id reassignment.
CREATE POLICY time_entries_update_own_or_manager
  ON public.time_entries FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1
    FROM public.staff actor
    WHERE actor.user_id = (SELECT auth.uid())
      AND actor.is_active = true
      AND (
        (actor.id = time_entries.staff_id AND actor.business_id = time_entries.business_id)
        OR (actor.business_id = time_entries.business_id AND actor.role IN ('owner','admin','manager'))
      )
  ))
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = time_entries.staff_id
        AND target.business_id = time_entries.business_id
        AND target.is_active = true
    )
    AND EXISTS (
      SELECT 1
      FROM public.staff actor
      WHERE actor.user_id = (SELECT auth.uid())
        AND actor.is_active = true
        AND (
          (actor.id = time_entries.staff_id AND actor.business_id = time_entries.business_id)
          OR (actor.business_id = time_entries.business_id AND actor.role IN ('owner','admin','manager'))
        )
    )
  );

CREATE POLICY time_entries_delete_own_or_manager
  ON public.time_entries FOR DELETE TO authenticated
  USING (EXISTS (
    SELECT 1
    FROM public.staff actor
    WHERE actor.user_id = (SELECT auth.uid())
      AND actor.is_active = true
      AND (
        (actor.id = time_entries.staff_id AND actor.business_id = time_entries.business_id)
        OR (actor.business_id = time_entries.business_id AND actor.role IN ('owner','admin','manager'))
      )
  ));

DO $verify$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_policies
  WHERE schemaname='public' AND tablename='time_entries'
    AND policyname IN ('Staff can access time entries','Time entries manage');
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'legacy broad time-entry policies remain';
  END IF;
END
$verify$;
