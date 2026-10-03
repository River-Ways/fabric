-- Security red-team hardening: API key creation is an owner-only capability.
-- The underlying api_keys RLS policy is owner-only, but generate_api_key()
-- is SECURITY DEFINER and therefore must enforce the same authorization
-- boundary itself.
CREATE OR REPLACE FUNCTION public.generate_api_key(p_name TEXT)
RETURNS TABLE(key TEXT, key_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_key TEXT;
  v_key_id UUID;
  v_key_hash TEXT;
  v_prefix TEXT;
  v_staff public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid()
    AND COALESCE(is_active, active, true) = true
  ORDER BY created_at ASC
  LIMIT 1;

  IF v_staff.id IS NULL OR v_staff.role <> 'owner' THEN
    RAISE EXCEPTION 'Not authorized' USING errcode = '42501';
  END IF;

  IF p_name IS NULL OR length(trim(p_name)) = 0 THEN
    RAISE EXCEPTION 'API key name is required' USING errcode = '22023';
  END IF;

  v_key := 'aven_' || encode(gen_random_bytes(32), 'hex');
  v_key_hash := encode(sha256(v_key::bytea), 'hex');
  v_prefix := substring(v_key, 1, 8);

  INSERT INTO public.api_keys (id, business_id, staff_id, name, key_hash, key_prefix)
  VALUES (gen_random_uuid(), v_staff.business_id, v_staff.id, trim(p_name), v_key_hash, v_prefix)
  RETURNING id INTO v_key_id;

  RETURN QUERY SELECT v_key, v_key_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.generate_api_key(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_api_key(TEXT) TO authenticated;
