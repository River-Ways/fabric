-- Bind field-visit creation to the explicitly selected business.
-- Older clients may omit p_business_id only when the caller has exactly one
-- active direct staff membership; multi-business callers must supply it.
DROP FUNCTION IF EXISTS public.create_field_visit(
  uuid,text,text,text,numeric,numeric,numeric,timestamptz,text
);

CREATE OR REPLACE FUNCTION public.create_field_visit(
  p_assigned_staff_id uuid,
  p_customer_name text,
  p_customer_phone text DEFAULT NULL,
  p_customer_address text DEFAULT NULL,
  p_lat numeric DEFAULT NULL,
  p_lng numeric DEFAULT NULL,
  p_radius_meters numeric DEFAULT 150,
  p_scheduled_at timestamptz DEFAULT NULL,
  p_notes text DEFAULT NULL,
  p_business_id uuid DEFAULT NULL
) RETURNS public.field_visits
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_business_id uuid;
  v_actor_count integer;
  v_staff public.staff%ROWTYPE;
  v_assignee public.staff%ROWTYPE;
  v_visit public.field_visits%ROWTYPE;
BEGIN
  IF p_business_id IS NULL THEN
    SELECT count(*) INTO v_actor_count
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true);

    IF v_actor_count = 0 THEN
      RAISE EXCEPTION 'Not authorized to create field visits.' USING ERRCODE='42501';
    END IF;
    IF v_actor_count <> 1 THEN
      RAISE EXCEPTION 'Business id is required for multi-business users.' USING ERRCODE='22023';
    END IF;

    SELECT s.business_id INTO v_business_id
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
    LIMIT 1;
  ELSE
    v_business_id := p_business_id;
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in the selected business.' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner','admin','manager','team_lead') THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_assignee
  FROM public.staff s
  WHERE s.id = p_assigned_staff_id
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_assignee.id IS NULL THEN
    RAISE EXCEPTION 'INVALID_ASSIGNEE' USING ERRCODE='P0001';
  END IF;

  IF p_radius_meters IS NULL OR p_radius_meters < 0 OR p_radius_meters > 50000 THEN
    RAISE EXCEPTION 'INVALID_RADIUS' USING ERRCODE='22023';
  END IF;

  INSERT INTO public.field_visits(
    business_id, assigned_staff_id, customer_name, customer_phone,
    customer_address, latitude, longitude, radius_meters, scheduled_at,
    notes, created_by
  ) VALUES (
    v_business_id, p_assigned_staff_id, p_customer_name, p_customer_phone,
    p_customer_address, p_lat, p_lng, p_radius_meters, p_scheduled_at,
    p_notes, v_staff.id
  )
  RETURNING * INTO v_visit;

  RETURN v_visit;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_field_visit(
  uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_field_visit(
  uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid
) TO authenticated;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  IF to_regprocedure('public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid)') IS NULL
     OR to_regprocedure('public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'Field visit creation must expose only the explicit-business signature';
  END IF;

  SELECT pg_get_functiondef(
    'public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid)'::regprocedure
  ) INTO v_definition;

  IF position('AUTH.UID()' IN upper(v_definition)) = 0
     OR position('S.BUSINESS_ID = V_BUSINESS_ID' IN upper(v_definition)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_definition)) = 0
     OR position('COALESCE(S.ACTIVE, TRUE)' IN upper(v_definition)) = 0
     OR position('COALESCE(S.IS_ACTIVE, TRUE)' IN upper(v_definition)) = 0
     OR position('S.ID = P_ASSIGNED_STAFF_ID' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'Field visit creation lacks caller, target-business or assignee authorization';
  END IF;

  IF NOT has_function_privilege('authenticated',
       'public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Field visit creation execute grants are incorrect';
  END IF;
END
$verify$;
