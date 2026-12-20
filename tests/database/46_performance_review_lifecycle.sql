-- Appraisal lifecycle and history.
--
-- Proves the five distinct authorisations, the finalised-immutability guard,
-- the audited correction path, and that acknowledgement is not agreement.
-- Every forbidden operation is attempted deliberately: a happy-path pass alone
-- would also pass on a trigger that never fires.
--
-- Run after the full chain. Self-contained: own org/business/staff, rolled back.

BEGIN;

DO $fixture$
DECLARE
  v_org UUID := 'e9000000-0000-7000-8000-000000000001';
  v_biz UUID := 'e9000000-0000-7000-8000-000000000002';
  v_other_biz UUID := 'e9000000-0000-7000-8000-000000000003';
BEGIN
  INSERT INTO public.organizations (id, name, owner_id)
  VALUES (v_org, 'Lifecycle Probe Org', 'e9000000-0000-7000-8000-000000000010')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz, 'Lifecycle Probe Co', v_org),
    (v_other_biz, 'Other Lifecycle Co', v_org)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e9000000-0000-7000-8000-000000000010', 'lc-owner@probe.test'),
    ('e9000000-0000-7000-8000-000000000011', 'lc-manager@probe.test'),
    ('e9000000-0000-7000-8000-000000000012', 'lc-subject@probe.test'),
    ('e9000000-0000-7000-8000-000000000013', 'lc-admin@probe.test'),
    ('e9000000-0000-7000-8000-000000000014', 'lc-outsider@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active) VALUES
    ('e9000000-0000-7000-8000-000000000020', v_biz,
     'e9000000-0000-7000-8000-000000000010', 'Owner', 'Owner', 'lc-owner@probe.test', 'owner', 'owner', true, true),
    ('e9000000-0000-7000-8000-000000000021', v_biz,
     'e9000000-0000-7000-8000-000000000011', 'Manager', 'Manager', 'lc-manager@probe.test', 'manager', 'staff', true, true),
    ('e9000000-0000-7000-8000-000000000022', v_biz,
     'e9000000-0000-7000-8000-000000000012', 'Subject', 'Subject', 'lc-subject@probe.test', 'staff', 'staff', true, true),
    ('e9000000-0000-7000-8000-000000000023', v_biz,
     'e9000000-0000-7000-8000-000000000013', 'Admin', 'Admin', 'lc-admin@probe.test', 'admin', 'staff', true, true),
    ('e9000000-0000-7000-8000-000000000024', v_other_biz,
     'e9000000-0000-7000-8000-000000000014', 'Outsider', 'Outsider', 'lc-outsider@probe.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END
$fixture$;

-- The review under test. Created as the owner would create it.
DO $create$
DECLARE
  v_id UUID;
BEGIN
  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status, rating_overall, strengths)
  VALUES
    ('e9000000-0000-7000-8000-000000000002',
     'e9000000-0000-7000-8000-000000000022',
     'e9000000-0000-7000-8000-000000000022',
     'e9000000-0000-7000-8000-000000000021',
     '2026-annual', 'pending', 4, 'Reliable delivery')
  RETURNING id INTO v_id;

  RAISE NOTICE 'PASS: a review starts pending (id %)', v_id;
END
$create$;

-- 1. Submission: the subject may open their own self-assessment, once.
DO $submit_subject$
DECLARE
  v_review UUID;
  v_status TEXT;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000012', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  PERFORM public.submit_performance_review(v_review);

  SELECT status INTO v_status FROM public.performance_reviews WHERE id = v_review;
  IF v_status <> 'self_review' THEN
    RAISE EXCEPTION 'TEST FAIL: expected self_review, got %', v_status;
  END IF;

  BEGIN
    PERFORM public.submit_performance_review(v_review);
    RAISE EXCEPTION 'TEST FAIL: the subject submitted twice';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  EXECUTE 'RESET ROLE';
  RAISE NOTICE 'PASS: the subject submits once, and only once';
END
$submit_subject$;

-- 2. Submission: the reviewer moves it to manager_review.
DO $submit_manager$
DECLARE
  v_review UUID;
  v_status TEXT;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000011', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  PERFORM public.submit_performance_review(v_review);

  SELECT status INTO v_status FROM public.performance_reviews WHERE id = v_review;
  EXECUTE 'RESET ROLE';

  IF v_status <> 'manager_review' THEN
    RAISE EXCEPTION 'TEST FAIL: expected manager_review, got %', v_status;
  END IF;
  RAISE NOTICE 'PASS: the reviewer submits the manager assessment';
END
$submit_manager$;

-- 3. Acknowledgement is the subject's alone.
DO $ack_denied_to_manager$
DECLARE
  v_review UUID;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000011', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  BEGIN
    PERFORM public.acknowledge_performance_review(v_review, 'acknowledged', NULL);
    RAISE EXCEPTION 'TEST FAIL: a manager acknowledged on the subject''s behalf';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  EXECUTE 'RESET ROLE';
  RAISE NOTICE 'PASS: a manager cannot acknowledge for the subject';
END
$ack_denied_to_manager$;

-- 4. A reservation or a refusal must state why.
DO $ack_requires_reason$
DECLARE
  v_review UUID;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000012', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  BEGIN
    PERFORM public.acknowledge_performance_review(v_review, 'declined', NULL);
    RAISE EXCEPTION 'TEST FAIL: a refusal without a reason was accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  EXECUTE 'RESET ROLE';
  RAISE NOTICE 'PASS: a refusal without a reason is rejected';
END
$ack_requires_reason$;

-- 5. Acknowledgement with reservations records the state and does not touch
--    the assessment. "Received and discussed" is not "agreed with".
DO $ack_with_reservations$
DECLARE
  v_review UUID;
  v_state TEXT;
  v_ack BOOLEAN;
  v_rating NUMERIC;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000012', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  PERFORM public.acknowledge_performance_review(
    v_review, 'acknowledged_with_reservations', 'Discussed; I disagree with the delivery rating.');

  EXECUTE 'RESET ROLE';

  SELECT acknowledgement_state, reviewee_acknowledged, rating_overall
    INTO v_state, v_ack, v_rating
    FROM public.performance_reviews WHERE id = v_review;

  IF v_state <> 'acknowledged_with_reservations' THEN
    RAISE EXCEPTION 'TEST FAIL: acknowledgement_state is %', v_state;
  END IF;
  IF v_ack IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: the derived acknowledged flag was not set';
  END IF;
  IF v_rating <> 4 THEN
    RAISE EXCEPTION 'TEST FAIL: acknowledging changed the rating to %', v_rating;
  END IF;

  RAISE NOTICE 'PASS: acknowledgement with reservations is recorded and the rating is untouched';
END
$ack_with_reservations$;

-- 6. Sign-off completes the review, once.
DO $sign_off$
DECLARE
  v_review UUID;
  v_status TEXT;
  v_signed TIMESTAMPTZ;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000011', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  PERFORM public.sign_off_performance_review(v_review);

  BEGIN
    PERFORM public.sign_off_performance_review(v_review);
    RAISE EXCEPTION 'TEST FAIL: the review was signed off twice';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  EXECUTE 'RESET ROLE';

  SELECT status, reviewer_signed_at INTO v_status, v_signed
    FROM public.performance_reviews WHERE id = v_review;

  IF v_status <> 'completed' OR v_signed IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: sign-off left status % / signed %', v_status, v_signed;
  END IF;
  RAISE NOTICE 'PASS: sign-off completes the review exactly once';
END
$sign_off$;

-- 7. A finalised review cannot be rewritten through the table.
DO $finalised_is_immutable$
DECLARE
  v_review UUID;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000011', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  BEGIN
    UPDATE public.performance_reviews SET rating_overall = 1 WHERE id = v_review;
    RAISE EXCEPTION 'TEST FAIL: a completed review was rewritten through the table';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  EXECUTE 'RESET ROLE';

  IF (SELECT rating_overall FROM public.performance_reviews WHERE id = v_review) <> 4 THEN
    RAISE EXCEPTION 'TEST FAIL: the rating changed despite the guard';
  END IF;

  RAISE NOTICE 'PASS: a completed review cannot be rewritten through the table';
END
$finalised_is_immutable$;

-- 8. Correction is owner/admin only, and must state a reason.
DO $correction_authorisation$
DECLARE
  v_review UUID;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  -- A manager may conduct a review but may not rewrite a finalised one.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000011', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.correct_performance_review(v_review, 'rating was recorded incorrectly', '{"rating_overall": 3}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: a manager corrected a finalised review';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  EXECUTE 'RESET ROLE';

  -- The owner may, but a reason is mandatory.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000010', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.correct_performance_review(v_review, 'typo', '{"rating_overall": 3}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: a correction with a meaningless reason was accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  -- Unknown fields are refused rather than silently ignored.
  BEGIN
    PERFORM public.correct_performance_review(v_review, 'recording the corrected rating', '{"salary": 1}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: an arbitrary column was corrected';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  EXECUTE 'RESET ROLE';
  RAISE NOTICE 'PASS: correction is owner/admin only, needs a reason, and refuses unknown fields';
END
$correction_authorisation$;

-- 9. The correction is applied, and the original remains recoverable.
DO $correction_is_audited$
DECLARE
  v_review UUID;
  v_result JSONB;
  v_before NUMERIC;
  v_after NUMERIC;
  v_actor UUID;
  v_reason TEXT;
  v_rating NUMERIC;
  v_corrected_at TIMESTAMPTZ;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000010', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_result := public.correct_performance_review(
    v_review, 'delivery rating corrected after the client escalation review', '{"rating_overall": 3}'::jsonb);
  EXECUTE 'RESET ROLE';

  SELECT rating_overall, corrected_at INTO v_rating, v_corrected_at
    FROM public.performance_reviews WHERE id = v_review;

  IF v_rating <> 3 THEN
    RAISE EXCEPTION 'TEST FAIL: the correction was not applied (rating %)', v_rating;
  END IF;
  IF v_corrected_at IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: corrected_at was not stamped';
  END IF;

  SELECT (changes -> 'rating_overall' ->> 'from')::numeric,
         (changes -> 'rating_overall' ->> 'to')::numeric,
         actor_staff_id,
         reason
    INTO v_before, v_after, v_actor, v_reason
    FROM public.performance_review_corrections
   WHERE review_id = v_review
   ORDER BY created_at DESC
   LIMIT 1;

  IF v_before <> 4 THEN
    RAISE EXCEPTION 'TEST FAIL: the original rating was not preserved (from %)', v_before;
  END IF;
  IF v_after <> 3 THEN
    RAISE EXCEPTION 'TEST FAIL: the new rating was not recorded (to %)', v_after;
  END IF;
  IF v_actor <> 'e9000000-0000-7000-8000-000000000020' THEN
    RAISE EXCEPTION 'TEST FAIL: the actor was not recorded';
  END IF;
  IF v_reason IS NULL OR length(v_reason) < 10 THEN
    RAISE EXCEPTION 'TEST FAIL: the reason was not recorded';
  END IF;

  IF (v_result ->> 'correction_id') IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: the RPC did not return the correction id';
  END IF;

  RAISE NOTICE 'PASS: correction is applied, attributed, reasoned, and the original value survives';
END
$correction_is_audited$;

-- 10. Duplicate creation is rejected by the database, not the form.
DO $duplicate_rejected$
BEGIN
  BEGIN
    INSERT INTO public.performance_reviews
      (business_id, staff_id, reviewee_id, reviewer_id, review_period, rating_overall)
    VALUES
      ('e9000000-0000-7000-8000-000000000002',
       'e9000000-0000-7000-8000-000000000022',
       'e9000000-0000-7000-8000-000000000022',
       'e9000000-0000-7000-8000-000000000021',
       '2026-annual', 5);
    RAISE EXCEPTION 'TEST FAIL: a duplicate appraisal cycle was accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- The same person with no stated period is the same ambiguity.
  BEGIN
    INSERT INTO public.performance_reviews
      (business_id, staff_id, reviewee_id, reviewer_id, review_period, rating_overall)
    VALUES
      ('e9000000-0000-7000-8000-000000000002',
       'e9000000-0000-7000-8000-000000000022',
       'e9000000-0000-7000-8000-000000000022',
       'e9000000-0000-7000-8000-000000000021',
       NULL, 5);
    INSERT INTO public.performance_reviews
      (business_id, staff_id, reviewee_id, reviewer_id, review_period, rating_overall)
    VALUES
      ('e9000000-0000-7000-8000-000000000002',
       'e9000000-0000-7000-8000-000000000022',
       'e9000000-0000-7000-8000-000000000022',
       'e9000000-0000-7000-8000-000000000021',
       NULL, 4);
    RAISE EXCEPTION 'TEST FAIL: two open-ended appraisals for one person were accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  RAISE NOTICE 'PASS: duplicate cycles are rejected by the database';
END
$duplicate_rejected$;

-- 11. The correction history is readable by the subject, not by a foreign tenant.
DO $history_visibility$
DECLARE
  v_review UUID;
  v_seen INTEGER;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000012', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  SELECT count(*) INTO v_seen FROM public.performance_review_corrections;
  EXECUTE 'RESET ROLE';
  IF v_seen = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: the subject cannot see the correction to their own review';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000014', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  SELECT count(*) INTO v_seen FROM public.performance_review_corrections;
  EXECUTE 'RESET ROLE';
  IF v_seen <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: a foreign tenant saw % correction row(s)', v_seen;
  END IF;

  RAISE NOTICE 'PASS: correction history is visible to the subject and denied to a foreign tenant';
END
$history_visibility$;

-- 12. The history is append-only for clients: it is written by the governed
--     RPC, never by a table write. 998 re-grants table privileges late in the
--     chain, so the control must hold through RLS rather than through the
--     grant alone — this proves the row-level denial is what stops a write.
DO $history_is_append_only$
DECLARE
  v_review UUID;
  v_deleted INTEGER;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE staff_id = 'e9000000-0000-7000-8000-000000000022'
     AND review_period = '2026-annual';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000010', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  BEGIN
    INSERT INTO public.performance_review_corrections
      (review_id, business_id, actor_staff_id, reason, changes)
    VALUES
      (v_review, 'e9000000-0000-7000-8000-000000000002',
       'e9000000-0000-7000-8000-000000000020',
       'fabricated history entry for the test', '{"rating_overall": {"from": 3, "to": 5}}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: a client wrote a correction row directly';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  -- Denied either by the grant (no late re-grant yet) or by RLS (the shipped
  -- chain): both outcomes mean the client removed nothing.
  BEGIN
    DELETE FROM public.performance_review_corrections WHERE review_id = v_review;
    GET DIAGNOSTICS v_deleted = ROW_COUNT;
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_deleted := 0;
  END;

  EXECUTE 'RESET ROLE';

  IF v_deleted <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: a client deleted % correction row(s)', v_deleted;
  END IF;

  RAISE NOTICE 'PASS: correction history is append-only for clients';
END
$history_is_append_only$;

ROLLBACK;
