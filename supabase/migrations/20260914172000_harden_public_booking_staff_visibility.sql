-- Public booking should expose only active bookable staff.
CREATE OR REPLACE FUNCTION public.get_public_booking_context(p_business_slug TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_business_id UUID;
  v_business_name TEXT;
  v_slug TEXT;
  v_services JSONB;
  v_staff JSONB;
BEGIN
  SELECT b.id, b.name, b.slug
    INTO v_business_id, v_business_name, v_slug
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT COALESCE(jsonb_agg(
    jsonb_build_object(
      'id', s.id,
      'name', s.name,
      'description', s.description,
      'duration_minutes', s.duration_minutes,
      'price', s.price,
      'color', s.color
    ) ORDER BY s.name
  ), '[]'::jsonb)
  INTO v_services
  FROM public.services s
  WHERE s.business_id = v_business_id
    AND s.is_active = TRUE;

  SELECT COALESCE(jsonb_agg(
    jsonb_build_object(
      'id', st.id,
      'full_name', st.full_name,
      'avatar_url', st.avatar_url,
      'bio', st.bio
    ) ORDER BY st.full_name
  ), '[]'::jsonb)
  INTO v_staff
  FROM public.staff st
  WHERE st.business_id = v_business_id
    AND st.active = TRUE;

  RETURN jsonb_build_object(
    'business', jsonb_build_object(
      'id', v_business_id,
      'business_name', v_business_name,
      'slug', v_slug
    ),
    'services', v_services,
    'staff', v_staff
  );
END;
$$;
