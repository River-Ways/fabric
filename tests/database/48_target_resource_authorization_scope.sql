-- Target-resource authorization regression for HR, field operations,
-- receipts and meeting recordings.
-- A multi-business identity is staff in A and manager in B. Target resource
-- business B must determine the authority row; A must never win by LIMIT 1.

BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('e8000000-0000-8000-8000-000000000001', 'Target Resource Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e8000000-0000-8000-8000-000000000002', 'Target Resource A', 'e8000000-0000-8000-8000-000000000001'),
    ('e8000000-0000-8000-8000-000000000003', 'Target Resource B', 'e8000000-0000-8000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e8000000-0000-8000-8000-000000000004', 'target-actor@probe.test'),
    ('e8000000-0000-8000-8000-000000000005', 'target-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    -- Lower-privilege A membership first to expose unscoped LIMIT 1.
    ('e8000000-0000-8000-8000-000000000006', 'e8000000-0000-8000-8000-000000000002',
     'e8000000-0000-8000-8000-000000000004', 'Actor A', 'Actor A', 'actor.a@probe.test', 'staff', 'staff', true, true),
    ('e8000000-0000-8000-8000-000000000007', 'e8000000-0000-8000-8000-000000000003',
     'e8000000-0000-8000-8000-000000000004', 'Actor B', 'Actor B', 'actor.b@probe.test', 'manager', 'staff', true, true),
    ('e8000000-0000-8000-8000-000000000008', 'e8000000-0000-8000-8000-000000000003',
     'e8000000-0000-8000-8000-000000000004', 'Target B', 'Target B', 'target.b@probe.test', 'staff', 'staff', true, true),
    ('e8000000-0000-8000-8000-000000000009', 'e8000000-0000-8000-8000-000000000002',
     'e8000000-0000-8000-8000-000000000005', 'Foreign A', 'Foreign A', 'foreign.a@probe.test', 'manager', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.meetings (id, business_id, staff_id, title, date, start_time)
  VALUES (
    'e8000000-0000-8000-8000-000000000010',
    'e8000000-0000-8000-8000-000000000003',
    'e8000000-0000-8000-8000-000000000007',
    'Target business meeting',
    current_date,
    time '10:00'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.meeting_media (
    id, meeting_id, media_type, storage_path, processing_status
  ) VALUES (
    'e8000000-0000-8000-8000-000000000011',
    'e8000000-0000-8000-8000-000000000010',
    'recording',
    'meetings/e8000000-0000-8000-8000-000000000010/existing-recording.webm',
    'available'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.meeting_captures (
    id, business_id, meeting_id, creator_id, title, capture_type,
    storage_path, processing_status
  ) VALUES (
    'e8000000-0000-8000-8000-000000000012',
    'e8000000-0000-8000-8000-000000000003',
    'e8000000-0000-8000-8000-000000000010',
    'e8000000-0000-8000-8000-000000000007',
    'Target business capture',
    'screen',
    'meetings/capture-e8000000-0000-8000-8000-000000000012/existing.webm',
    'available'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.field_visits (
    id, business_id, assigned_staff_id, customer_name
  ) VALUES (
    'e8000000-0000-8000-8000-000000000013',
    'e8000000-0000-8000-8000-000000000003',
    'e8000000-0000-8000-8000-000000000007',
    'Target business customer'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leave_types (id, business_id, name, days_per_year, is_paid, is_active)
  VALUES (
    'e8000000-0000-8000-8000-000000000014',
    'e8000000-0000-8000-8000-000000000003',
    'Target annual leave', 20, true, true
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leave_balances (
    id, staff_id, leave_type_id, year, total_days, used_days, pending_days
  ) VALUES (
    'e8000000-0000-8000-8000-000000000015',
    'e8000000-0000-8000-8000-000000000008',
    'e8000000-0000-8000-8000-000000000014',
    EXTRACT(YEAR FROM current_date)::integer, 20, 0, 2
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.receipt_documents (
    id, business_id, uploaded_by, storage_path, original_filename, status
  ) VALUES
    ('e8000000-0000-8000-8000-000000000016',
     'e8000000-0000-8000-8000-000000000003',
     'e8000000-0000-8000-8000-000000000007',
     'receipts/target-business/receipt-a.pdf', 'receipt-a.pdf', 'uploaded'),
    ('e8000000-0000-8000-8000-000000000017',
     'e8000000-0000-8000-8000-000000000003',
     'e8000000-0000-8000-8000-000000000007',
     'receipts/target-business/receipt-b.pdf', 'receipt-b.pdf', 'uploaded')
  ON CONFLICT (id) DO NOTHING;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
END
$fixture$;

DO $contract$
DECLARE
  v_list text;
  v_path text;
  v_leave text;
  v_start text;
  v_complete text;
BEGIN
  SELECT pg_get_functiondef('public.list_recordings(uuid)'::regprocedure) INTO v_list;
  SELECT pg_get_functiondef('public.create_recording_upload_path(uuid,uuid,text)'::regprocedure) INTO v_path;
  SELECT pg_get_functiondef('public.update_leave_balance(uuid,uuid,numeric,text)'::regprocedure) INTO v_leave;
  SELECT pg_get_functiondef('public.start_field_visit(uuid,numeric,numeric,numeric,text,text,uuid)'::regprocedure) INTO v_start;
  SELECT pg_get_functiondef('public.complete_field_visit(uuid,text,text,numeric,numeric,numeric,text,text,uuid)'::regprocedure) INTO v_complete;

  IF position('M.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_list)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: list_recordings does not constrain media to the target meeting business';
  END IF;
  IF position('V_TARGET_BUSINESS_ID' IN upper(v_path)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_path)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: recording upload path does not resolve unique target-business membership';
  END IF;
  IF position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_leave)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_leave)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: leave balance authority is not target-business scoped';
  END IF;
  IF position('FV.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_start)) = 0
     OR position('FV.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_complete)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: field visit lifecycle is not target-business scoped';
  END IF;
END
$contract$;

-- A member of A only cannot inspect or mutate a meeting in B.
DO $negative$
DECLARE
  v_result jsonb;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e8000000-0000-8000-8000-000000000005', 'role', 'authenticated')::text,
    false
  );

  v_result := public.list_recordings('e8000000-0000-8000-8000-000000000010');
  IF v_result->>'error' IS DISTINCT FROM 'Not authorized' THEN
    RAISE EXCEPTION 'TEST FAIL: foreign business meeting recordings were returned';
  END IF;

  BEGIN
    PERFORM public.create_recording_upload_path(
      'e8000000-0000-8000-8000-000000000010', NULL, 'recording'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user created a recording upload path';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: foreign recording upload path is denied';
  END;

  BEGIN
    PERFORM public.create_capture(
      'Foreign capture', 'screen', NULL,
      'e8000000-0000-8000-8000-000000000010'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user created a capture linked to business B';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: foreign capture creation is denied';
  END;

  IF public.finalize_recording(
    'meetings/e8000000-0000-8000-8000-000000000010/existing-recording.webm',
    12, 2048, 'e8000000-0000-8000-8000-000000000010', NULL
  ) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: foreign user finalized a recording in business B';
  END IF;

  IF public.generate_recording_signed_url(
    'meetings/e8000000-0000-8000-8000-000000000010/existing-recording.webm', 3600
  ) IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: foreign user received a recording authorization path';
  END IF;

  BEGIN
    PERFORM public.update_leave_balance(
      'e8000000-0000-8000-8000-000000000008',
      'e8000000-0000-8000-8000-000000000014',
      1, 'approve'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user changed leave balance in business B';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: foreign leave balance update is denied';
  END;

  BEGIN
    PERFORM public.start_field_visit(
      'e8000000-0000-8000-8000-000000000013',
      NULL, NULL, NULL, 'probe', 'online',
      'e8000000-0000-8000-8000-000000000018'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user started a field visit in business B';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: foreign field visit start is denied';
  END;

  BEGIN
    PERFORM public.finalize_receipt_extraction(
      'e8000000-0000-8000-8000-000000000016',
      'foreign text', '{}'::jsonb
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user finalized a receipt in business B';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: foreign receipt extraction is denied';
  END;

  BEGIN
    PERFORM public.confirm_receipt('e8000000-0000-8000-8000-000000000016');
    RAISE EXCEPTION 'TEST FAIL: foreign user confirmed a receipt in business B';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: foreign receipt confirmation is denied';
  END;
END
$negative$;

-- The target-business B membership governs these operations even though A was
-- inserted first with a lower role.
DO $positive$
DECLARE
  v_result jsonb;
  v_path text;
  v_capture_path text;
  v_capture jsonb;
  v_kind text;
  v_used numeric;
  v_pending numeric;
  v_receipt_status text;
  v_confirmed_by uuid;
  v_transaction uuid;
  v_visit_status text;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e8000000-0000-8000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  v_result := public.list_recordings('e8000000-0000-8000-8000-000000000010');
  IF v_result->>'error' IS NOT NULL
     OR jsonb_array_length(v_result->'meeting_media') <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: active B member could not list B recordings';
  END IF;

  v_path := public.create_recording_upload_path(
    'e8000000-0000-8000-8000-000000000010', NULL, 'recording'
  );
  IF v_path IS NULL OR position('e8000000-0000-8000-8000-000000000010' IN v_path) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: recording path was not created for target business B meeting';
  END IF;

  v_capture := public.create_capture(
    'B capture', 'screen', 'target business capture',
    'e8000000-0000-8000-8000-000000000010'
  );
  IF v_capture->>'capture_id' IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: active B member could not create B capture';
  END IF;

  v_capture_path := public.create_recording_upload_path(
    NULL, (v_capture->>'capture_id')::uuid, 'capture'
  );
  IF v_capture_path IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.meeting_captures c
       WHERE c.id = (v_capture->>'capture_id')::uuid
         AND c.business_id = 'e8000000-0000-8000-8000-000000000003'
         AND c.storage_path = v_capture_path
     ) THEN
    RAISE EXCEPTION 'TEST FAIL: capture upload path was not persisted to its tenant-owned row';
  END IF;
  IF public.finalize_recording(
    v_capture_path, 15, 4096, NULL, (v_capture->>'capture_id')::uuid
  ) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: persisted capture upload path could not be finalized';
  END IF;

  IF public.finalize_recording(v_path, 10, 1024, 'e8000000-0000-8000-8000-000000000010', NULL)
     IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: active B member could not finalize B recording';
  END IF;

  IF public.generate_recording_signed_url(v_path, 3600) IS DISTINCT FROM v_path THEN
    RAISE EXCEPTION 'TEST FAIL: active B member could not authorize B recording playback';
  END IF;

  PERFORM public.update_leave_balance(
    'e8000000-0000-8000-8000-000000000008',
    'e8000000-0000-8000-8000-000000000014',
    2, 'approve'
  );
  SELECT used_days, pending_days INTO v_used, v_pending
  FROM public.leave_balances
  WHERE id = 'e8000000-0000-8000-8000-000000000015';
  IF v_used IS DISTINCT FROM 2 OR v_pending IS DISTINCT FROM 0 THEN
    RAISE EXCEPTION 'TEST FAIL: leave balance did not update in target business B';
  END IF;

  v_result := public.start_field_visit(
    'e8000000-0000-8000-8000-000000000013',
    NULL, NULL, NULL, 'probe', 'online',
    'e8000000-0000-8000-8000-000000000019'
  );
  IF v_result->>'ok' IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'TEST FAIL: B assignee could not start B field visit';
  END IF;

  v_result := public.complete_field_visit(
    'e8000000-0000-8000-8000-000000000013',
    'completed', 'target business completion',
    NULL, NULL, NULL, 'probe', 'online',
    'e8000000-0000-8000-8000-000000000020'
  );
  IF v_result->>'status' IS DISTINCT FROM 'completed' THEN
    RAISE EXCEPTION 'TEST FAIL: B assignee could not complete B field visit';
  END IF;

  PERFORM public.finalize_receipt_extraction(
    'e8000000-0000-8000-8000-000000000016',
    'verified receipt text',
    jsonb_build_object('vendor','Probe Vendor','total','25','currency','NGN')
  );
  SELECT status INTO v_receipt_status
  FROM public.receipt_documents
  WHERE id = 'e8000000-0000-8000-8000-000000000016';
  IF v_receipt_status IS DISTINCT FROM 'extracted' THEN
    RAISE EXCEPTION 'TEST FAIL: B receipt extraction did not persist';
  END IF;

  v_transaction := public.confirm_receipt('e8000000-0000-8000-8000-000000000016');
  SELECT status, confirmed_by INTO v_receipt_status, v_confirmed_by
  FROM public.receipt_documents
  WHERE id = 'e8000000-0000-8000-8000-000000000016';
  IF v_receipt_status IS DISTINCT FROM 'confirmed'
     OR v_confirmed_by IS DISTINCT FROM 'e8000000-0000-8000-8000-000000000007'
     OR v_transaction IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.cashflow_entries ce
       WHERE ce.id = v_transaction
         AND ce.business_id = 'e8000000-0000-8000-8000-000000000003'
     ) THEN
    RAISE EXCEPTION 'TEST FAIL: receipt confirmation did not remain in target business B';
  END IF;

  PERFORM public.finalize_receipt_extraction(
    'e8000000-0000-8000-8000-000000000017',
    'second receipt text',
    jsonb_build_object('vendor','Probe Vendor','total','10')
  );
  IF public.reject_receipt('e8000000-0000-8000-8000-000000000017') IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: active B member could not reject B receipt';
  END IF;
END
$positive$;

DO $privileges$
BEGIN
  IF has_function_privilege('authenticated', 'public.expire_recordings()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.expire_recordings()', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.expire_recordings()', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: expire_recordings is not service-role only';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.update_leave_balance(uuid,uuid,numeric,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.update_leave_balance(uuid,uuid,numeric,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: update_leave_balance(uuid,uuid,numeric,text) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.start_field_visit(uuid,numeric,numeric,numeric,text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.start_field_visit(uuid,numeric,numeric,numeric,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: start_field_visit(uuid,numeric,numeric,numeric,text,text,uuid) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.complete_field_visit(uuid,text,text,numeric,numeric,numeric,text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.complete_field_visit(uuid,text,text,numeric,numeric,numeric,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: complete_field_visit(uuid,text,text,numeric,numeric,numeric,text,text,uuid) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.finalize_receipt_extraction(uuid,text,jsonb)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.finalize_receipt_extraction(uuid,text,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: finalize_receipt_extraction(uuid,text,jsonb) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.confirm_receipt(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.confirm_receipt(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: confirm_receipt(uuid) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.reject_receipt(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.reject_receipt(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: reject_receipt(uuid) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.create_recording_upload_path(uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_recording_upload_path(uuid,uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: create_recording_upload_path(uuid,uuid,text) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.create_capture(text,text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_capture(text,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: create_capture(text,text,text,uuid) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.finalize_recording(text,integer,bigint,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.finalize_recording(text,integer,bigint,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: finalize_recording(text,integer,bigint,uuid,uuid) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.generate_recording_signed_url(text,integer)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.generate_recording_signed_url(text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: generate_recording_signed_url(text,integer) must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.list_recordings(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.list_recordings(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: list_recordings(uuid) must be authenticated-only';
  END IF;
END
$privileges$;

ROLLBACK;
