-- Time-off approval is a privileged workflow. The original SECURITY DEFINER
-- RPCs updated requests by ID without checking caller role or tenant.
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
  IF NOT v_service_role AND auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT r.id, r.business_id, r.staff_id, r.status
  INTO v_request
  FROM public.time_off_requests r
  WHERE r.id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Time-off request not found' USING ERRCODE = 'P0002';
  END IF;

  IF NOT v_service_role THEN
    SELECT s.id, s.business_id, s.role
    INTO v_actor
    FROM public.get_current_staff() s
    WHERE s.business_id = v_request.business_id
      AND s.role IN ('owner','admin','manager')
    LIMIT 1;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized to approve this request' USING ERRCODE = '42501';
    END IF;

    IF v_request.staff_id = v_actor.id THEN
      RAISE EXCEPTION 'Self-approval is not allowed' USING ERRCODE = '42501';
    END IF;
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
  IF NOT v_service_role AND auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT r.id, r.business_id, r.staff_id, r.status
  INTO v_request
  FROM public.time_off_requests r
  WHERE r.id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Time-off request not found' USING ERRCODE = 'P0002';
  END IF;

  IF NOT v_service_role THEN
    SELECT s.id, s.business_id, s.role
    INTO v_actor
    FROM public.get_current_staff() s
    WHERE s.business_id = v_request.business_id
      AND s.role IN ('owner','admin','manager')
    LIMIT 1;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized to deny this request' USING ERRCODE = '42501';
    END IF;

    IF v_request.staff_id = v_actor.id THEN
      RAISE EXCEPTION 'Self-denial is not allowed' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_request.status IS DISTINCT FROM 'pending' THEN
    RAISE EXCEPTION 'Time-off request is not pending' USING ERRCODE = '22023';
  END IF;

  UPDATE public.time_off_requests
  SET status = 'denied',
      denial_reason = NULLIF(BTRIM(p_reason), ''),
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
