-- Target-resource authorization for HR, field operations, receipts and recordings.
--
-- These SECURITY DEFINER RPCs previously selected an arbitrary active staff
-- row before resolving the resource's business. Several paths also trusted a
-- caller-supplied meeting ID without scoping the returned media to its tenant.
-- Resolve the target business first, then prove one active direct membership
-- in that exact business before reading or mutating tenant data.

BEGIN;

CREATE OR REPLACE FUNCTION public.update_leave_balance(
  p_staff_id uuid,
  p_leave_type_id uuid,
  p_days numeric,
  p_type text DEFAULT 'approve'
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_target_business_id uuid;
  v_actor_count integer;
  v_actor public.staff%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
BEGIN
  SELECT s.business_id INTO v_target_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id
  FOR UPDATE;

  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Leave balance target is not available.' USING ERRCODE='42501';
  END IF;

  IF p_days IS NULL OR p_days <= 0 OR p_days > 366 THEN
    RAISE EXCEPTION 'invalid leave days' USING ERRCODE='22023';
  END IF;
  IF p_type IS NULL OR p_type NOT IN ('approve','reject','pending') THEN
    RAISE EXCEPTION 'invalid balance operation' USING ERRCODE='22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.leave_types lt
    WHERE lt.id = p_leave_type_id
      AND lt.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Leave type is not available in the target business.' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business.' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL OR v_actor.role IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_balance
  FROM public.leave_balances
  WHERE staff_id = p_staff_id
    AND leave_type_id = p_leave_type_id
    AND year = EXTRACT(YEAR FROM NOW())::INT
  FOR UPDATE;

  IF v_balance.id IS NULL THEN
    RAISE EXCEPTION 'Leave balance not found.' USING ERRCODE='P0002';
  END IF;

  IF p_type = 'approve' THEN
    IF v_balance.used_days + p_days > v_balance.total_days THEN
      RAISE EXCEPTION 'leave balance exceeded';
    END IF;
    UPDATE public.leave_balances
    SET used_days = used_days + p_days,
        pending_days = GREATEST(pending_days - p_days, 0),
        updated_at = NOW()
    WHERE id = v_balance.id;
  ELSIF p_type = 'reject' THEN
    UPDATE public.leave_balances
    SET pending_days = GREATEST(pending_days - p_days, 0),
        updated_at = NOW()
    WHERE id = v_balance.id;
  ELSE
    IF v_balance.pending_days + p_days > v_balance.total_days - v_balance.used_days THEN
      RAISE EXCEPTION 'leave balance exceeded';
    END IF;
    UPDATE public.leave_balances
    SET pending_days = pending_days + p_days,
        updated_at = NOW()
    WHERE id = v_balance.id;
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.start_field_visit(
  p_visit_id uuid,
  p_lat numeric DEFAULT NULL,
  p_lng numeric DEFAULT NULL,
  p_accuracy_meters numeric DEFAULT NULL,
  p_device text DEFAULT NULL,
  p_network_state text DEFAULT 'online',
  p_client_event_id uuid DEFAULT gen_random_uuid()
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_visit public.field_visits%ROWTYPE;
  v_target_business_id uuid;
  v_actor_count integer;
  v_now timestamptz := now();
  v_distance numeric;
  v_verification text := 'unverified';
  v_reason text := 'Customer location not configured';
  v_event_id uuid;
BEGIN
  SELECT fv.business_id INTO v_target_business_id
  FROM public.field_visits fv
  WHERE fv.id = p_visit_id
  FOR UPDATE;

  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='VISIT_NOT_ASSIGNED';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (SELECT auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='VISIT_NOT_ASSIGNED';
  END IF;

  SELECT * INTO v_visit
  FROM public.field_visits fv
  WHERE fv.id = p_visit_id
    AND fv.business_id = v_target_business_id
  FOR UPDATE;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.id = v_visit.assigned_staff_id
    AND s.user_id = (SELECT auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_visit.id IS NULL OR v_staff.id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='VISIT_NOT_ASSIGNED';
  END IF;
  IF v_visit.status IN ('completed','cancelled') THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='VISIT_CLOSED';
  END IF;

  IF p_lat IS NOT NULL AND p_lng IS NOT NULL AND v_visit.customer_location IS NOT NULL THEN
    v_distance := extensions.st_distance(
      v_visit.customer_location,
      extensions.st_setsrid(
        extensions.st_makepoint(p_lng::double precision, p_lat::double precision), 4326
      )::extensions.geography
    );
    IF v_distance <= v_visit.radius_meters THEN
      v_verification := 'verified';
      v_reason := 'Within customer location radius';
    ELSE
      v_verification := 'outside_geofence';
      v_reason := 'Outside customer location radius';
    END IF;
  END IF;

  UPDATE public.field_visits
  SET status = CASE WHEN v_verification = 'verified' THEN 'verified' ELSE 'arrived' END,
      arrived_at = v_now,
      arrival_lat = p_lat,
      arrival_lng = p_lng,
      arrival_accuracy_meters = p_accuracy_meters,
      arrival_distance_meters = v_distance,
      arrival_verification_status = v_verification,
      arrival_verification_reason = v_reason,
      updated_at = v_now
  WHERE id = v_visit.id
  RETURNING * INTO v_visit;

  INSERT INTO public.field_visit_events(
    business_id, visit_id, staff_id, event_type, client_event_id,
    captured_at, server_received_at, latitude, longitude, accuracy_meters,
    distance_meters, verification_status, verification_reason, device, network_state
  ) VALUES (
    v_target_business_id, v_visit.id, v_staff.id,
    CASE WHEN v_verification = 'verified' THEN 'verified' ELSE 'arrived' END,
    p_client_event_id, v_now, v_now, p_lat, p_lng, p_accuracy_meters,
    v_distance, v_verification, v_reason, p_device, p_network_state
  )
  ON CONFLICT(client_event_id) DO NOTHING
  RETURNING id INTO v_event_id;

  RETURN jsonb_build_object(
    'ok', true, 'visit_id', v_visit.id,
    'event_id', COALESCE(v_event_id, p_client_event_id),
    'status', v_visit.status,
    'verification_status', v_verification,
    'distance_meters', v_distance
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_field_visit(
  p_visit_id uuid,
  p_outcome text,
  p_notes text DEFAULT NULL,
  p_lat numeric DEFAULT NULL,
  p_lng numeric DEFAULT NULL,
  p_accuracy_meters numeric DEFAULT NULL,
  p_device text DEFAULT NULL,
  p_network_state text DEFAULT 'online',
  p_client_event_id uuid DEFAULT gen_random_uuid()
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_visit public.field_visits%ROWTYPE;
  v_target_business_id uuid;
  v_actor_count integer;
  v_now timestamptz := now();
  v_distance numeric;
  v_verification text := 'unverified';
  v_reason text := 'Customer location not configured';
  v_event_id uuid;
BEGIN
  SELECT fv.business_id INTO v_target_business_id
  FROM public.field_visits fv
  WHERE fv.id = p_visit_id
  FOR UPDATE;

  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='VISIT_NOT_ASSIGNED';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (SELECT auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='VISIT_NOT_ASSIGNED';
  END IF;

  SELECT * INTO v_visit
  FROM public.field_visits fv
  WHERE fv.id = p_visit_id
    AND fv.business_id = v_target_business_id
  FOR UPDATE;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.id = v_visit.assigned_staff_id
    AND s.user_id = (SELECT auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_visit.id IS NULL OR v_staff.id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='VISIT_NOT_ASSIGNED';
  END IF;
  IF v_visit.status IN ('completed','cancelled') THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='VISIT_CLOSED';
  END IF;

  IF p_lat IS NOT NULL AND p_lng IS NOT NULL AND v_visit.customer_location IS NOT NULL THEN
    v_distance := extensions.st_distance(
      v_visit.customer_location,
      extensions.st_setsrid(
        extensions.st_makepoint(p_lng::double precision, p_lat::double precision), 4326
      )::extensions.geography
    );
    IF v_distance <= v_visit.radius_meters THEN
      v_verification := 'verified';
      v_reason := 'Within customer location radius';
    ELSE
      v_verification := 'outside_geofence';
      v_reason := 'Outside customer location radius';
    END IF;
  END IF;

  UPDATE public.field_visits
  SET status = 'completed',
      completed_at = v_now,
      completion_lat = p_lat,
      completion_lng = p_lng,
      completion_accuracy_meters = p_accuracy_meters,
      completion_distance_meters = v_distance,
      completion_verification_status = v_verification,
      completion_verification_reason = v_reason,
      outcome = p_outcome,
      notes = COALESCE(p_notes, notes),
      updated_at = v_now
  WHERE id = v_visit.id
  RETURNING * INTO v_visit;

  INSERT INTO public.field_visit_events(
    business_id, visit_id, staff_id, event_type, client_event_id,
    captured_at, server_received_at, latitude, longitude, accuracy_meters,
    distance_meters, verification_status, verification_reason, device,
    network_state, payload
  ) VALUES (
    v_target_business_id, v_visit.id, v_staff.id, 'completed',
    p_client_event_id, v_now, v_now, p_lat, p_lng, p_accuracy_meters,
    v_distance, v_verification, v_reason, p_device, p_network_state,
    jsonb_build_object('outcome', p_outcome)
  )
  ON CONFLICT(client_event_id) DO NOTHING
  RETURNING id INTO v_event_id;

  RETURN jsonb_build_object(
    'ok', true, 'visit_id', v_visit.id,
    'event_id', COALESCE(v_event_id, p_client_event_id),
    'status', 'completed',
    'verification_status', v_verification,
    'distance_meters', v_distance
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.finalize_receipt_extraction(
  p_receipt_id uuid,
  p_raw_text text,
  p_fields jsonb
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_receipt public.receipt_documents%ROWTYPE;
  v_staff public.staff%ROWTYPE;
  v_actor_count integer;
  v_target_business_id uuid;
BEGIN
  SELECT * INTO v_receipt
  FROM public.receipt_documents r
  WHERE r.id = p_receipt_id
  FOR UPDATE;

  IF v_receipt.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE='P0002';
  END IF;
  v_target_business_id := v_receipt.business_id;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Only active members of the receipt business can finalize receipts.' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  UPDATE public.receipt_documents SET
    status = 'extracted',
    raw_text = p_raw_text,
    vendor = NULLIF(p_fields->>'vendor', ''),
    receipt_number = NULLIF(p_fields->>'receipt_number', ''),
    receipt_date = NULLIF(p_fields->>'receipt_date', '')::DATE,
    currency = COALESCE(NULLIF(p_fields->>'currency', ''), 'NGN'),
    subtotal = NULLIF(p_fields->>'subtotal', '')::NUMERIC,
    tax = NULLIF(p_fields->>'tax', '')::NUMERIC,
    discount = NULLIF(p_fields->>'discount', '')::NUMERIC,
    total = NULLIF(p_fields->>'total', '')::NUMERIC,
    payment_method = NULLIF(p_fields->>'payment_method', ''),
    category = NULLIF(p_fields->>'category', ''),
    expense_account = NULLIF(p_fields->>'expense_account', ''),
    line_items = COALESCE(p_fields->'line_items', '[]'::jsonb),
    field_confidence = COALESCE(p_fields->'field_confidence', '{}'::jsonb),
    overall_confidence = NULLIF(p_fields->>'overall_confidence', '')::NUMERIC
  WHERE id = p_receipt_id
    AND business_id = v_target_business_id
    AND status IN ('uploaded', 'processing', 'extracted');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE='P0002';
  END IF;
  RETURN TRUE;
END;
$function$;

CREATE OR REPLACE FUNCTION public.confirm_receipt(p_receipt_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_receipt public.receipt_documents%ROWTYPE;
  v_actor_count integer;
  v_entry_id uuid;
BEGIN
  SELECT * INTO v_receipt
  FROM public.receipt_documents r
  WHERE r.id = p_receipt_id
  FOR UPDATE;

  IF v_receipt.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found.' USING ERRCODE='P0002';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_receipt.business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Only active members of the receipt business can confirm receipts.' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_receipt.business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_receipt.status = 'confirmed' AND v_receipt.linked_transaction_id IS NOT NULL THEN
    RETURN v_receipt.linked_transaction_id;
  END IF;
  IF v_receipt.status <> 'extracted' THEN
    RAISE EXCEPTION 'Receipt must be extracted before confirmation.' USING ERRCODE='23514';
  END IF;
  IF v_receipt.total IS NULL OR v_receipt.total <= 0 THEN
    RAISE EXCEPTION 'A receipt needs a total amount before it can be confirmed.' USING ERRCODE='23514';
  END IF;

  INSERT INTO public.cashflow_entries (
    business_id, type, category, amount, description, date, staff_id
  ) VALUES (
    v_receipt.business_id,
    'expense',
    COALESCE(v_receipt.category, 'operations'),
    v_receipt.total,
    COALESCE(
      'Receipt: ' || v_receipt.vendor,
      'Receipt ' || COALESCE(v_receipt.receipt_number, p_receipt_id::TEXT)
    ),
    COALESCE(v_receipt.receipt_date, CURRENT_DATE),
    v_staff.id
  )
  RETURNING id INTO v_entry_id;

  UPDATE public.receipt_documents
  SET status = 'confirmed',
      linked_transaction_id = v_entry_id,
      confirmed_by = v_staff.id,
      confirmed_at = now()
  WHERE id = p_receipt_id
    AND business_id = v_receipt.business_id;

  RETURN v_entry_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.reject_receipt(p_receipt_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_receipt public.receipt_documents%ROWTYPE;
  v_actor_count integer;
BEGIN
  SELECT * INTO v_receipt
  FROM public.receipt_documents r
  WHERE r.id = p_receipt_id
  FOR UPDATE;

  IF v_receipt.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE='P0002';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_receipt.business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Only active members of the receipt business can reject receipts.' USING ERRCODE='42501';
  END IF;

  UPDATE public.receipt_documents
  SET status = 'rejected'
  WHERE id = p_receipt_id
    AND business_id = v_receipt.business_id
    AND status IN ('uploaded', 'processing', 'extracted');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE='P0002';
  END IF;
  RETURN TRUE;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_recording_upload_path(
  p_meeting_id uuid DEFAULT NULL,
  p_capture_id uuid DEFAULT NULL,
  p_media_type text DEFAULT 'recording'
) RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_target_business_id uuid;
  v_meeting_business_id uuid;
  v_capture_business_id uuid;
  v_actor_count integer;
  v_path text;
BEGIN
  IF p_meeting_id IS NULL AND p_capture_id IS NULL THEN
    RAISE EXCEPTION 'Either p_meeting_id or p_capture_id is required' USING ERRCODE='22023';
  END IF;
  IF p_media_type IS NULL OR p_media_type NOT IN ('recording','transcript','capture','chat_export') THEN
    RAISE EXCEPTION 'Unsupported media type' USING ERRCODE='22023';
  END IF;

  IF p_meeting_id IS NOT NULL THEN
    SELECT m.business_id INTO v_meeting_business_id
    FROM public.meetings m
    WHERE m.id = p_meeting_id;
    IF v_meeting_business_id IS NULL THEN
      RAISE EXCEPTION 'Meeting not found or not authorized' USING ERRCODE='42501';
    END IF;
  END IF;

  IF p_capture_id IS NOT NULL THEN
    SELECT c.business_id INTO v_capture_business_id
    FROM public.meeting_captures c
    WHERE c.id = p_capture_id
      AND c.deleted_at IS NULL;
    IF v_capture_business_id IS NULL THEN
      RAISE EXCEPTION 'Capture not found or not authorized' USING ERRCODE='42501';
    END IF;
  END IF;

  IF v_meeting_business_id IS NOT NULL
     AND v_capture_business_id IS NOT NULL
     AND v_meeting_business_id IS DISTINCT FROM v_capture_business_id THEN
    RAISE EXCEPTION 'Meeting and capture belong to different businesses' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_meeting_business_id, v_capture_business_id);

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized for recording business' USING ERRCODE='42501';
  END IF;

  IF p_meeting_id IS NOT NULL THEN
    INSERT INTO public.meeting_media(meeting_id, media_type, storage_path, processing_status)
    VALUES (
      p_meeting_id,
      p_media_type,
      'meetings/' || p_meeting_id::text || '/' ||
        extract(epoch FROM now())::bigint::text || '-' || gen_random_uuid()::text,
      'pending'
    )
    RETURNING storage_path INTO v_path;
  ELSE
    v_path := 'meetings/capture-' || p_capture_id::text || '/' ||
      extract(epoch FROM now())::bigint::text || '-' || gen_random_uuid()::text;

    -- Keep the generated object path attached to the capture row. Otherwise
    -- finalize_recording() cannot resolve the path back to its tenant-owned
    -- resource and will reject a legitimate capture upload.
    UPDATE public.meeting_captures
    SET storage_path = v_path,
        processing_status = 'pending'
    WHERE id = p_capture_id
      AND business_id = v_target_business_id
      AND deleted_at IS NULL;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Capture not found or not authorized' USING ERRCODE='42501';
    END IF;
  END IF;

  RETURN v_path;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_capture(
  p_title text,
  p_capture_type text DEFAULT 'screen',
  p_description text DEFAULT NULL,
  p_meeting_id uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_target_business_id uuid;
  v_staff public.staff%ROWTYPE;
  v_actor_count integer;
  v_capture_id uuid;
  v_path text;
BEGIN
  IF p_title IS NULL OR btrim(p_title) = '' THEN
    RAISE EXCEPTION 'Capture title is required' USING ERRCODE='22023';
  END IF;
  IF p_capture_type IS NULL OR p_capture_type NOT IN ('screen','camera','screen_with_camera','audio_only') THEN
    RAISE EXCEPTION 'Invalid capture type' USING ERRCODE='22023';
  END IF;

  IF p_meeting_id IS NOT NULL THEN
    SELECT m.business_id INTO v_target_business_id
    FROM public.meetings m
    WHERE m.id = p_meeting_id;
    IF v_target_business_id IS NULL THEN
      RAISE EXCEPTION 'Meeting not found or not authorized' USING ERRCODE='42501';
    END IF;
  ELSE
    SELECT count(*), min(s.business_id::text)::uuid
      INTO v_actor_count, v_target_business_id
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true);
    IF v_actor_count <> 1 THEN
      RAISE EXCEPTION 'A meeting or unambiguous business membership is required to create a capture' USING ERRCODE='22023';
    END IF;
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized for capture business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  v_path := 'meetings/capture-' || extract(epoch FROM now())::bigint::text ||
    '-' || gen_random_uuid()::text;

  INSERT INTO public.meeting_captures (
    business_id, title, description, capture_type, storage_path,
    processing_status, creator_id, meeting_id
  ) VALUES (
    v_target_business_id, p_title, p_description, p_capture_type, v_path,
    'pending', v_staff.id, p_meeting_id
  )
  RETURNING id INTO v_capture_id;

  BEGIN
    PERFORM public.emit_business_event(
      v_target_business_id,
      'capture_created',
      v_capture_id,
      jsonb_build_object('capture_type', p_capture_type, 'meeting_id', p_meeting_id)
    );
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  RETURN jsonb_build_object('capture_id', v_capture_id, 'upload_path', v_path);
END;
$function$;

CREATE OR REPLACE FUNCTION public.finalize_recording(
  p_storage_path text,
  p_duration_seconds integer DEFAULT NULL,
  p_size_bytes bigint DEFAULT NULL,
  p_meeting_id uuid DEFAULT NULL,
  p_capture_id uuid DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_target_business_id uuid;
  v_business_count integer;
  v_actor_count integer;
  v_updated integer := 0;
  v_capture_updated integer := 0;
BEGIN
  IF p_storage_path IS NULL OR btrim(p_storage_path) = '' THEN
    RETURN false;
  END IF;

  WITH targets AS (
    SELECT m.business_id
    FROM public.meeting_media mm
    JOIN public.meetings m ON m.id = mm.meeting_id
    WHERE mm.storage_path = p_storage_path
      AND (p_meeting_id IS NULL OR mm.meeting_id = p_meeting_id)
    UNION
    SELECT c.business_id
    FROM public.meeting_captures c
    WHERE c.storage_path = p_storage_path
      AND (p_capture_id IS NULL OR c.id = p_capture_id)
  )
  SELECT count(*), (array_agg(business_id))[1]
    INTO v_business_count, v_target_business_id
  FROM (SELECT DISTINCT business_id FROM targets) scoped;

  IF v_business_count <> 1 OR v_target_business_id IS NULL THEN
    RETURN false;
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RETURN false;
  END IF;

  UPDATE public.meeting_media mm
  SET processing_status = 'available',
      duration_seconds = GREATEST(p_duration_seconds, 0),
      size_bytes = GREATEST(p_size_bytes, 0)
  FROM public.meetings m
  WHERE mm.meeting_id = m.id
    AND mm.storage_path = p_storage_path
    AND m.business_id = v_target_business_id
    AND (p_meeting_id IS NULL OR mm.meeting_id = p_meeting_id);
  GET DIAGNOSTICS v_updated = ROW_COUNT;

  UPDATE public.meeting_captures c
  SET processing_status = 'available',
      duration_seconds = GREATEST(p_duration_seconds, 0),
      size_bytes = GREATEST(p_size_bytes, 0)
  WHERE c.storage_path = p_storage_path
    AND c.business_id = v_target_business_id
    AND (p_capture_id IS NULL OR c.id = p_capture_id);
  GET DIAGNOSTICS v_capture_updated = ROW_COUNT;

  IF v_updated + v_capture_updated = 0 THEN
    RETURN false;
  END IF;

  BEGIN
    PERFORM public.emit_business_event(
      v_target_business_id,
      'recording_finalized',
      COALESCE(p_meeting_id, p_capture_id),
      jsonb_build_object('duration', p_duration_seconds, 'size', p_size_bytes)
    );
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.generate_recording_signed_url(
  p_storage_path text,
  p_expires_seconds integer DEFAULT 3600
) RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_target_business_id uuid;
  v_business_count integer;
  v_actor_count integer;
BEGIN
  IF p_storage_path IS NULL OR btrim(p_storage_path) = '' THEN
    RETURN NULL;
  END IF;

  WITH targets AS (
    SELECT m.business_id
    FROM public.meeting_media mm
    JOIN public.meetings m ON m.id = mm.meeting_id
    WHERE mm.storage_path = p_storage_path
      AND mm.deleted_at IS NULL
    UNION
    SELECT c.business_id
    FROM public.meeting_captures c
    WHERE c.storage_path = p_storage_path
      AND c.deleted_at IS NULL
  )
  SELECT count(*), (array_agg(business_id))[1]
    INTO v_business_count, v_target_business_id
  FROM (SELECT DISTINCT business_id FROM targets) scoped;

  IF v_business_count <> 1 OR v_target_business_id IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RETURN NULL;
  END IF;

  RETURN p_storage_path;
END;
$function$;

CREATE OR REPLACE FUNCTION public.list_recordings(
  p_meeting_id uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_target_business_id uuid;
  v_media jsonb := '[]'::jsonb;
  v_captures jsonb := '[]'::jsonb;
BEGIN
  IF p_meeting_id IS NOT NULL THEN
    SELECT m.business_id INTO v_target_business_id
    FROM public.meetings m
    WHERE m.id = p_meeting_id;

    IF v_target_business_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.get_current_staff() s
      WHERE s.business_id = v_target_business_id
    ) THEN
      RETURN jsonb_build_object('error', 'Not authorized');
    END IF;

    SELECT COALESCE(jsonb_agg(
      jsonb_build_object(
        'id', mm.id, 'meeting_id', mm.meeting_id, 'media_type', mm.media_type,
        'storage_path', mm.storage_path, 'duration_seconds', mm.duration_seconds,
        'size_bytes', mm.size_bytes, 'processing_status', mm.processing_status,
        'created_at', mm.created_at
      ) ORDER BY mm.created_at DESC
    ), '[]'::jsonb)
    INTO v_media
    FROM public.meeting_media mm
    JOIN public.meetings m ON m.id = mm.meeting_id
    WHERE mm.meeting_id = p_meeting_id
      AND m.business_id = v_target_business_id
      AND mm.processing_status = 'available'
      AND mm.deleted_at IS NULL;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM public.get_current_staff()) THEN
      RETURN jsonb_build_object('error', 'Not authorized');
    END IF;

    SELECT COALESCE(jsonb_agg(
      jsonb_build_object(
        'id', c.id, 'meeting_id', c.meeting_id, 'title', c.title,
        'description', c.description, 'capture_type', c.capture_type,
        'storage_path', c.storage_path, 'duration_seconds', c.duration_seconds,
        'size_bytes', c.size_bytes, 'processing_status', c.processing_status,
        'view_count', c.view_count, 'created_at', c.created_at
      ) ORDER BY c.created_at DESC
    ), '[]'::jsonb)
    INTO v_captures
    FROM public.meeting_captures c
    WHERE c.business_id IN (
      SELECT s.business_id FROM public.get_current_staff() s
    )
      AND c.processing_status = 'available'
      AND c.deleted_at IS NULL;
  END IF;

  RETURN jsonb_build_object(
    'meeting_media', COALESCE(v_media, '[]'::jsonb),
    'captures', COALESCE(v_captures, '[]'::jsonb)
  );
END;
$function$;

-- expire_recordings is a platform retention worker, not an authenticated user
-- RPC. An authenticated caller must never be able to trigger a global cleanup.
REVOKE ALL ON FUNCTION public.expire_recordings() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_recordings() TO service_role;

REVOKE ALL ON FUNCTION public.update_leave_balance(uuid,uuid,numeric,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_leave_balance(uuid,uuid,numeric,text) TO authenticated;

REVOKE ALL ON FUNCTION public.start_field_visit(uuid,numeric,numeric,numeric,text,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_field_visit(uuid,numeric,numeric,numeric,text,text,uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.complete_field_visit(uuid,text,text,numeric,numeric,numeric,text,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_field_visit(uuid,text,text,numeric,numeric,numeric,text,text,uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.finalize_receipt_extraction(uuid,text,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_receipt_extraction(uuid,text,jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.confirm_receipt(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.confirm_receipt(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.reject_receipt(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reject_receipt(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.create_recording_upload_path(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_recording_upload_path(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.create_capture(text,text,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_capture(text,text,text,uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.finalize_recording(text,integer,bigint,uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_recording(text,integer,bigint,uuid,uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.generate_recording_signed_url(text,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_recording_signed_url(text,integer) TO authenticated;
REVOKE ALL ON FUNCTION public.list_recordings(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_recordings(uuid) TO authenticated;

DO $verify$
DECLARE
  v_leave text;
  v_start_visit text;
  v_complete_visit text;
  v_finalize_receipt text;
  v_confirm_receipt text;
  v_create_path text;
  v_list_recordings text;
  v_expire text;
BEGIN
  SELECT pg_get_functiondef('public.update_leave_balance(uuid,uuid,numeric,text)'::regprocedure) INTO v_leave;
  SELECT pg_get_functiondef('public.start_field_visit(uuid,numeric,numeric,numeric,text,text,uuid)'::regprocedure) INTO v_start_visit;
  SELECT pg_get_functiondef('public.complete_field_visit(uuid,text,text,numeric,numeric,numeric,text,text,uuid)'::regprocedure) INTO v_complete_visit;
  SELECT pg_get_functiondef('public.finalize_receipt_extraction(uuid,text,jsonb)'::regprocedure) INTO v_finalize_receipt;
  SELECT pg_get_functiondef('public.confirm_receipt(uuid)'::regprocedure) INTO v_confirm_receipt;
  SELECT pg_get_functiondef('public.create_recording_upload_path(uuid,uuid,text)'::regprocedure) INTO v_create_path;
  SELECT pg_get_functiondef('public.list_recordings(uuid)'::regprocedure) INTO v_list_recordings;
  SELECT pg_get_functiondef('public.expire_recordings()'::regprocedure) INTO v_expire;

  IF position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_leave)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_leave)) = 0 THEN
    RAISE EXCEPTION 'update_leave_balance is not target-business scoped';
  END IF;
  IF position('FV.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_start_visit)) = 0
     OR position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_start_visit)) = 0
     OR position('FV.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_complete_visit)) = 0
     OR position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_complete_visit)) = 0 THEN
    RAISE EXCEPTION 'field visit lifecycle RPCs are not target-business scoped';
  END IF;
  IF position('BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_finalize_receipt)) = 0
     OR position('S.BUSINESS_ID = V_RECEIPT.BUSINESS_ID' IN upper(v_confirm_receipt)) = 0 THEN
    RAISE EXCEPTION 'receipt RPCs are not target-business scoped';
  END IF;
  IF position('M.BUSINESS_ID' IN upper(v_create_path)) = 0
     OR position('V_TARGET_BUSINESS_ID' IN upper(v_create_path)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_create_path)) = 0
     OR position('M.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_list_recordings)) = 0 THEN
    RAISE EXCEPTION 'recording RPCs are not scoped to the target meeting business';
  END IF;
  IF has_function_privilege('authenticated','public.expire_recordings()','EXECUTE')
     OR NOT has_function_privilege('service_role','public.expire_recordings()','EXECUTE') THEN
    RAISE EXCEPTION 'expire_recordings must be service-role only';
  END IF;
END;
$verify$;

COMMIT;
