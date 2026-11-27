-- Security hardening: bind manual time entries to a verified active staff row.
-- The old function selected business_id and staff_id independently from all
-- memberships. The explicit overload supports the currently selected business;
-- the original signature remains as a deterministic compatibility wrapper.

CREATE OR REPLACE FUNCTION public.add_manual_time_entry(
  p_description text,
  p_start_time timestamptz,
  p_end_time timestamptz,
  p_billable boolean,
  p_tags text[],
  p_business_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
DECLARE
  v_entry_id uuid;
  v_staff_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'Business membership required' USING ERRCODE = '42501';
  END IF;

  IF p_start_time IS NULL OR p_end_time IS NULL OR p_end_time <= p_start_time THEN
    RAISE EXCEPTION 'A valid start and end time are required' USING ERRCODE = '22023';
  END IF;

  IF NULLIF(btrim(p_description), '') IS NULL OR length(p_description) > 1000 THEN
    RAISE EXCEPTION 'A description of 1 to 1000 characters is required' USING ERRCODE = '22023';
  END IF;

  IF COALESCE(cardinality(p_tags), 0) > 20 THEN
    RAISE EXCEPTION 'No more than 20 tags are allowed' USING ERRCODE = '22023';
  END IF;

  -- Resolve the staff ID from the exact business selected by the app.
  SELECT s.id INTO v_staff_id
  FROM public.get_current_staff() AS current_staff
  JOIN public.staff AS s ON s.id = current_staff.id
  WHERE s.business_id = p_business_id
  LIMIT 1;

  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Active membership in the selected business is required'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.time_entries (
    business_id, staff_id, description, start_time, end_time,
    is_manual, billable, tags, status
  ) VALUES (
    p_business_id, v_staff_id, btrim(p_description), p_start_time, p_end_time,
    true, COALESCE(p_billable, true), COALESCE(p_tags, '{}'::text[]), 'stopped'
  )
  RETURNING id INTO v_entry_id;

  RETURN v_entry_id;
END;
$function$;

-- Preserve older clients. Resolve both identifiers from one active membership
-- row, with a stable order. New clients must use the explicit-business overload.
CREATE OR REPLACE FUNCTION public.add_manual_time_entry(
  p_description text,
  p_start_time timestamptz,
  p_end_time timestamptz,
  p_billable boolean DEFAULT true,
  p_tags text[] DEFAULT '{}'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
BEGIN
  SELECT s.business_id INTO v_business_id
  FROM public.get_current_staff() AS current_staff
  JOIN public.staff AS s ON s.id = current_staff.id
  ORDER BY s.created_at ASC NULLS LAST, s.id ASC
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Active business membership required' USING ERRCODE = '42501';
  END IF;

  RETURN public.add_manual_time_entry(
    p_description, p_start_time, p_end_time, p_billable, p_tags, v_business_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.add_manual_time_entry(text, timestamptz, timestamptz, boolean, text[])
  FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.add_manual_time_entry(text, timestamptz, timestamptz, boolean, text[], uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.add_manual_time_entry(text, timestamptz, timestamptz, boolean, text[])
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_manual_time_entry(text, timestamptz, timestamptz, boolean, text[], uuid)
  TO authenticated;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.add_manual_time_entry(text,timestamptz,timestamptz,boolean,text[])'::regprocedure
  ) INTO v_definition;

  IF position('get_current_staff' IN v_definition) = 0
     OR position('ORDER BY s.created_at' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Legacy manual time entry wrapper is not deterministic';
  END IF;

  SELECT pg_get_functiondef(
    'public.add_manual_time_entry(text,timestamptz,timestamptz,boolean,text[],uuid)'::regprocedure
  ) INTO v_definition;

  IF position('s.business_id = p_business_id' IN v_definition) = 0
     OR position('p_end_time <= p_start_time' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Selected-business manual time entry authorization is incomplete';
  END IF;

  IF has_function_privilege(
    'anon',
    'public.add_manual_time_entry(text,timestamptz,timestamptz,boolean,text[],uuid)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'Anonymous callers must not execute manual time entry';
  END IF;
END;
$verify$;
