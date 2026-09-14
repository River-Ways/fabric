-- Security closure: internal status/audit sinks must not be writable by browser-authenticated callers.
REVOKE EXECUTE ON FUNCTION public.update_sms_status(text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_sms_status(text,text,text) TO service_role;

REVOKE EXECUTE ON FUNCTION public.log_audit_event(text,text,uuid,text,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.log_audit_event(text,text,uuid,text,jsonb) TO service_role;

-- Tighten leave approval to an active membership while retaining tenant and
-- approver identity checks.
CREATE OR REPLACE FUNCTION public.approve_leave_request(
  p_request_id uuid,
  p_approved_by uuid,
  p_comments text DEFAULT NULL
) RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_staff public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid()
    AND COALESCE(is_active, active, true)
  LIMIT 1;

  IF v_staff.id IS NULL
     OR v_staff.role NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_request.staff_id
      AND s.business_id = v_staff.business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.leave_requests
  SET status='approved',
      approved_by=v_staff.id,
      approved_at=now(),
      rejection_reason=p_comments,
      updated_at=now()
  WHERE id=p_request_id;

  UPDATE public.leave_balances
  SET used_days=used_days+v_request.total_days,
      pending_days=greatest(pending_days-v_request.total_days,0),
      updated_at=now()
  WHERE staff_id=v_request.staff_id
    AND leave_type_id=v_request.leave_type_id;

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id=p_request_id);
END;
$function$;
