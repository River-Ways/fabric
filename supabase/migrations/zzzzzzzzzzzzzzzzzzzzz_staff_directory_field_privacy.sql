-- Field-level privacy for the staff directory (COL-03).
--
-- Defect: `staff_member_read` is row-level only and the `authenticated` role holds
-- SELECT on every `staff` column, so any business member could read any
-- colleague's `date_of_birth` and `emergency_contact` — personal data the UI
-- itself describes as "Visible to authorized HR/admin users" (src/pages/Profile.tsx).
-- Reading the row through PostgREST returns the columns; masking in React is not
-- a control.
--
-- Fix: revoke column-level SELECT on the two sensitive columns for `authenticated`
-- and expose only the two legitimate use cases through SECURITY DEFINER RPCs:
--
--   * `staff_visible_birthdays()` — month/day only, for every business member.
--     The Company Wall birthday feature needs the *day*, never the year, so the
--     RPC never returns a year and cannot leak the age or full date of birth.
--   * `staff_hr_sensitive(uuid)`  — full date of birth and emergency contact, for
--     the member themselves and for owner/admin only.
--
-- `phone` deliberately stays readable: it is approved professional directory
-- information ("find and contact colleagues"), which is why only the two personal
-- fields are revoked.

-- ---------- safe birthday projection ----------
CREATE OR REPLACE FUNCTION public.staff_visible_birthdays()
RETURNS TABLE(
  staff_id uuid,
  display_name text,
  department text,
  avatar_url text,
  birth_month integer,
  birth_day integer
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
  SELECT s.id,
         COALESCE(NULLIF(s.full_name, ''), s.name),
         s.department,
         s.avatar_url,
         EXTRACT(MONTH FROM s.date_of_birth)::integer,
         EXTRACT(DAY   FROM s.date_of_birth)::integer
  FROM public.staff s
  WHERE s.date_of_birth IS NOT NULL
    AND s.business_id IN (
      SELECT accessible.business_id FROM public.get_current_accessible_businesses() accessible
    );
$function$;

-- ---------- HR-restricted detail ----------
CREATE OR REPLACE FUNCTION public.staff_hr_sensitive(p_staff_id uuid)
RETURNS TABLE(date_of_birth date, emergency_contact text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
  SELECT s.date_of_birth, s.emergency_contact
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND (
      s.user_id = auth.uid()
      OR EXISTS (
        SELECT 1
        FROM public.get_current_accessible_businesses() accessible
        WHERE accessible.business_id = s.business_id
          AND accessible.access_role IN ('owner', 'admin', 'group_owner', 'group_admin')
      )
    );
$function$;

-- ---------- least-privilege column grants ----------
-- The SELECT grant was table-wide, so a column REVOKE is a no-op: replace it with
-- an explicit per-column grant covering every column except the two sensitive
-- ones. `phone` stays readable as approved professional directory information.
REVOKE SELECT ON public.staff FROM authenticated;
REVOKE SELECT ON public.staff FROM anon;

GRANT SELECT (
  id, business_id, user_id, name, email, role, created_at, updated_at,
  full_name, job_title, active, is_active, phone, department, avatar_url,
  is_beta_tester, onboarding_completed, bio, hobbies,
  location, pronouns, active_role, member_kind
) ON public.staff TO authenticated;

REVOKE ALL ON FUNCTION public.staff_visible_birthdays() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.staff_hr_sensitive(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_visible_birthdays() TO authenticated;
GRANT EXECUTE ON FUNCTION public.staff_hr_sensitive(uuid) TO authenticated;

-- ---------- verify ----------
DO $verify$
DECLARE v_n integer;
BEGIN
  SELECT count(*) INTO v_n FROM pg_proc
   WHERE proname IN ('staff_visible_birthdays','staff_hr_sensitive') AND prosecdef;
  IF v_n <> 2 THEN
    RAISE EXCEPTION 'staff privacy helpers missing or not SECURITY DEFINER (% found)', v_n;
  END IF;

  SELECT count(*) INTO v_n
    FROM information_schema.column_privileges
   WHERE table_schema='public' AND table_name='staff'
     AND grantee='authenticated' AND privilege_type='SELECT'
     AND column_name IN ('date_of_birth','emergency_contact');
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'authenticated still holds SELECT on a sensitive staff column (% grants)', v_n;
  END IF;

  -- The birthday projection must expose only month/day, never a full date.
  SELECT count(*) INTO v_n
    FROM pg_proc
   WHERE proname='staff_visible_birthdays'
     AND pg_get_function_result(oid) ILIKE '%date_of_birth%';
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'staff_visible_birthdays returns the raw date_of_birth';
  END IF;
END
$verify$;
