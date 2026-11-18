-- The legacy no-argument birthday projection returned birthdays from every
-- business in get_current_staff(). Keep it for old clients only when the
-- caller has exactly one active staff row; multi-business callers must pass
-- the selected business explicitly.
CREATE OR REPLACE FUNCTION public.staff_visible_birthdays()
RETURNS TABLE(
  staff_id uuid,
  display_name text,
  department text,
  avatar_url text,
  birth_month integer,
  birth_day integer
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
BEGIN
  IF auth.uid() IS NULL OR (
    SELECT count(*) FROM public.get_current_staff()
  ) <> 1 THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT s.id,
         COALESCE(NULLIF(s.full_name, ''), s.name),
         s.department,
         s.avatar_url,
         EXTRACT(MONTH FROM s.date_of_birth)::integer,
         EXTRACT(DAY FROM s.date_of_birth)::integer
  FROM public.staff s
  WHERE s.date_of_birth IS NOT NULL
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)
    AND s.business_id = (
      SELECT cs.business_id FROM public.get_current_staff() cs
    );
END
$function$;

CREATE OR REPLACE FUNCTION public.staff_visible_birthdays(p_business_id uuid)
RETURNS TABLE(
  staff_id uuid,
  display_name text,
  department text,
  avatar_url text,
  birth_month integer,
  birth_day integer
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
DECLARE
  v_membership_count integer;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL THEN
    RETURN;
  END IF;

  SELECT count(*) INTO v_membership_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_membership_count <> 1 THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT s.id,
         COALESCE(NULLIF(s.full_name, ''), s.name),
         s.department,
         s.avatar_url,
         EXTRACT(MONTH FROM s.date_of_birth)::integer,
         EXTRACT(DAY FROM s.date_of_birth)::integer
  FROM public.staff s
  WHERE s.business_id = p_business_id
    AND s.date_of_birth IS NOT NULL
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
END
$function$;

REVOKE ALL ON FUNCTION public.staff_visible_birthdays() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.staff_visible_birthdays(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_visible_birthdays() TO authenticated;
GRANT EXECUTE ON FUNCTION public.staff_visible_birthdays(uuid) TO authenticated;

DO $verify$
DECLARE
  v_scoped text;
  v_legacy text;
BEGIN
  SELECT pg_get_functiondef('public.staff_visible_birthdays(uuid)'::regprocedure)
    INTO v_scoped;
  SELECT pg_get_functiondef('public.staff_visible_birthdays()'::regprocedure)
    INTO v_legacy;

  IF position('AUTH.UID()' IN upper(v_scoped)) = 0
     OR position('P_BUSINESS_ID' IN upper(v_scoped)) = 0
     OR position('V_MEMBERSHIP_COUNT <> 1' IN upper(v_scoped)) = 0
     OR position('COALESCE(S.ACTIVE, TRUE)' IN upper(v_scoped)) = 0
     OR position('COALESCE(S.IS_ACTIVE, TRUE)' IN upper(v_scoped)) = 0
     OR position('COUNT(*)' IN upper(v_legacy)) = 0 THEN
    RAISE EXCEPTION 'Birthday projection is not bound to a unique direct business membership';
  END IF;
END
$verify$;
