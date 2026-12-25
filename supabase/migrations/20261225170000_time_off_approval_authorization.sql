-- Time-off approval is a privileged workflow. The original SECURITY DEFINER
-- RPCs updated any request by ID without checking caller role or tenant.
CREATE OR REPLACE FUNCTION public.approve_time_off(p_request_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $fn$
DECLARE
  v_actor RECORD;
  v_request RECORD;
  v_service_role BOOLEAN := auth.role() = 'service_role';
BEGIN
  IF NOT v_service_role THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT s.id, s.business_id, s.role
    INTO v_actor
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.is_active = true
    ORDER BY s.created_at DESC
    LIMIT 1;

    IF NOT FOUND OR v_actor.business_id IS NULL
       OR v_actor.role NOT IN ('owner','admin','manager') THEN
      RAISE EXCEPTION 'Not authorized to approve time off' USING ERRCODE = '42501';
    END IF;
  END IF;

  SELECT r.id, r.business_id, r.staff_id, r.status
  INTO v_request
  FROM public.time_off_requests r
  WHERE r.id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Time-off request not found' USING ERRCODE = 'P0002';
  END IF;

  IF NOT v_service_role AND (
    v_request.business_id IS DISTINCT FROM v_actor.business_id
    OR v_request.staff_id = v_actor.id
  ) THEN
    RAISE EXCEPTION 'Not authorized to approve this request' USING ERRCODE = '42501';
  END IF;

  IF v_request.status IS DISTINCT FROM 'pending' THEN
    RAISE EXCEPTION 'Time-off request is not pending' USING ERRCODE = '22023';
  END IF;

  UPDATE public.time_off_requests
  SET status = 'approved',
      approved_by = CASE WHEN v_service_role THEN NULL ELSE v_actor.id END,
      approved_at = NOW(),
      updated_at = NOW()
  WHERE id = p_request_id
    AND business_id = v_request.business_id
    AND status = 'pending';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Time-off request changed before approval' USING ERRCODE = '40001';
  END IF;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.deny_time_off(p_request_id UUID, p_reason TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $fn$
DECLARE
  v_actor RECORD;
  v_request RECORD;
  v_service_role BOOLEAN := auth.role() = 'service_role';
BEGIN
  IF NOT v_service_role THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT s.id, s.business_id, s.role
    INTO v_actor
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.is_active = true
    ORDER BY s.created_at DESC
    LIMIT 1;

    IF NOT FOUND OR v_actor.business_id IS NULL
       OR v_actor.role NOT IN ('owner','admin','manager') THEN
      RAISE EXCEPTION 'Not authorized to deny time off' USING ERRCODE = '42501';
    END IF;
  END IF;

  SELECT r.id, r.business_id, r.staff_id, r.status
  INTO v_request
  FROM public.time_off_requests r
  WHERE r.id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Time-off request not found' USING ERRCODE = 'P0002';
  END IF;

  IF NOT v_service_role AND (
    v_request.business_id IS DISTINCT FROM v_actor.business_id
    OR v_request.staff_id = v_actor.id
  ) THEN
    RAISE EXCEPTION 'Not authorized to deny this request' USING ERRCODE = '42501';
  END IF;

  IF v_request.status IS DISTINCT FROM 'pending' THEN
    RAISE EXCEPTION 'Time-off request is not pending' USING ERRCODE = '22023';
  END IF;

  UPDATE public.time_off_requests
  SET status = 'denied',
      denial_reason = NULLIF(BTRIM(p_reason), ''),
      approved_by = CASE WHEN v_service_role THEN NULL ELSE v_actor.id END,
      approved_at = NOW(),
      updated_at = NOW()
  WHERE id = p_request_id
    AND business_id = v_request.business_id
    AND status = 'pending';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Time-off request changed before denial' USING ERRCODE = '40001';
  END IF;
END;
$fn$;

REVOKE ALL ON FUNCTION public.approve_time_off(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deny_time_off(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_time_off(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.deny_time_off(UUID, TEXT) TO authenticated, service_role;
