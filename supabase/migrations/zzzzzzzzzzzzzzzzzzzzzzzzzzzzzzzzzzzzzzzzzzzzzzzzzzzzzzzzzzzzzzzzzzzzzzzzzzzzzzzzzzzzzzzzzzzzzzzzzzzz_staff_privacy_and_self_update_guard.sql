-- Re-establish staff field privacy after legacy table-wide grants and
-- prevent a member from moving their own staff identity across tenants.
-- This migration is deliberately late in the ordered migration chain.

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
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT s.id,
         COALESCE(NULLIF(s.full_name, ''), s.name),
         s.department,
         s.avatar_url,
         EXTRACT(MONTH FROM s.date_of_birth)::integer,
         EXTRACT(DAY FROM s.date_of_birth)::integer
  FROM public.staff s
  WHERE s.date_of_birth IS NOT NULL
    AND s.business_id IN (
      SELECT cs.business_id FROM public.get_current_staff() cs
    );
$function$;

CREATE OR REPLACE FUNCTION public.staff_hr_sensitive(p_staff_id uuid)
RETURNS TABLE(date_of_birth date, emergency_contact text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT s.date_of_birth, s.emergency_contact
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND (
      s.user_id = auth.uid()
      OR EXISTS (
        SELECT 1 FROM public.get_current_staff() cs
        WHERE cs.business_id = s.business_id
          AND cs.role = ANY (ARRAY['owner', 'admin'])
      )
    );
$function$;

-- Remove table-wide SELECT (which exposes every column), then grant only
-- the existing directory allowlist. Intersect with live columns so this
-- remains safe across the known production/repository schema drift.
REVOKE SELECT ON TABLE public.staff FROM PUBLIC, authenticated, anon;
DO $grant_safe_staff_columns$
DECLARE
  v_columns text[];
BEGIN
  SELECT array_agg(format('%I', a.attname) ORDER BY requested.ordinality)
    INTO v_columns
  FROM unnest(ARRAY[
    'id','business_id','user_id','name','email','role','created_at','updated_at',
    'full_name','job_title','active','is_active','phone','department','avatar_url',
    'functional_role_id','is_beta_tester','onboarding_completed','bio','hobbies',
    'location','pronouns','active_role','member_kind'
  ]::text[]) WITH ORDINALITY AS requested(column_name, ordinality)
  JOIN pg_attribute a
    ON a.attrelid = 'public.staff'::regclass
   AND a.attname = requested.column_name
   AND a.attnum > 0
   AND NOT a.attisdropped;

  IF v_columns IS NULL OR cardinality(v_columns) = 0 THEN
    RAISE EXCEPTION 'No approved staff directory columns found; refusing broad grant';
  END IF;

  EXECUTE format(
    'GRANT SELECT (%s) ON TABLE public.staff TO authenticated',
    array_to_string(v_columns, ', ')
  );
END
$grant_safe_staff_columns$;

REVOKE ALL ON FUNCTION public.staff_visible_birthdays() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.staff_hr_sensitive(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_visible_birthdays() TO authenticated;
GRANT EXECUTE ON FUNCTION public.staff_hr_sensitive(uuid) TO authenticated;

-- A self-update policy that checks only user_id lets a member change their
-- own business_id. Require the new row to retain the same active membership
-- identity (staff id + business) derived from the pre-update row.
DROP POLICY IF EXISTS staff_self_update ON public.staff;
CREATE POLICY staff_self_update
  ON public.staff
  FOR UPDATE
  TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (
    user_id = auth.uid()
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.id = staff.id
        AND cs.business_id = staff.business_id
    )
  );

DO $verify$
DECLARE
  v_n integer;
BEGIN
  IF has_table_privilege('authenticated', 'public.staff', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated still has table-wide SELECT on staff';
  END IF;

  IF has_column_privilege('authenticated', 'public.staff', 'date_of_birth', 'SELECT')
     OR has_column_privilege('authenticated', 'public.staff', 'emergency_contact', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated still has SELECT on protected staff columns';
  END IF;

  SELECT count(*) INTO v_n
  FROM pg_proc
  WHERE pronamespace = 'public'::regnamespace
    AND proname IN ('staff_visible_birthdays', 'staff_hr_sensitive')
    AND prosecdef;
  IF v_n <> 2 THEN
    RAISE EXCEPTION 'Staff privacy RPCs missing or not SECURITY DEFINER (% found)', v_n;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'staff'
      AND policyname = 'staff_self_update'
      AND with_check ILIKE '%get_current_staff%'
      AND with_check ILIKE '%business_id%'
      AND with_check ILIKE '%id%'
  ) THEN
    RAISE EXCEPTION 'staff_self_update does not preserve the current tenant membership';
  END IF;
END
$verify$;
