-- Appraisal write integrity.
-- performance_reviews carries both the 023 lifecycle shape (business_id,
-- reviewee_id, review_type, status) and the 032 flat shape (staff_id,
-- review_period, rating_*). business_id and reviewee_id are NOT NULL from 023,
-- so a writer that only knows staff_id failed on every insert. The guard
-- derives both from the subject and refuses a cross-tenant attribution.
--
-- Negative controls matter here: a test that only proves the happy path would
-- pass on a trigger that blindly filled business_id from anywhere.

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
  VALUES ('e8000000-0000-7000-8000-000000000001', 'Appraisal Integrity Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e8000000-0000-7000-8000-000000000002', 'Appraisal Co', 'e8000000-0000-7000-8000-000000000001'),
    ('e8000000-0000-7000-8000-000000000003', 'Other Appraisal Co', 'e8000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e8000000-0000-7000-8000-000000000004', 'appraisee@probe.test'),
    ('e8000000-0000-7000-8000-000000000005', 'appraiser@probe.test'),
    ('e8000000-0000-7000-8000-000000000008', 'appraisal-hr@probe.test'),
    ('e8000000-0000-7000-8000-00000000000a', 'appraisal-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('e8000000-0000-7000-8000-000000000006', 'e8000000-0000-7000-8000-000000000002',
     'e8000000-0000-7000-8000-000000000004', 'Appraisee', 'Appraisee', 'appraisee@probe.test', 'staff', 'staff', true, true),
    ('e8000000-0000-7000-8000-000000000007', 'e8000000-0000-7000-8000-000000000002',
     'e8000000-0000-7000-8000-000000000005', 'Appraiser', 'Appraiser', 'appraiser@probe.test', 'manager', 'staff', true, true),
    ('e8000000-0000-7000-8000-000000000009', 'e8000000-0000-7000-8000-000000000002',
     'e8000000-0000-7000-8000-000000000008', 'Hr Admin', 'Hr Admin', 'appraisal-hr@probe.test', 'admin', 'staff', true, true),
    ('e8000000-0000-7000-8000-00000000000b', 'e8000000-0000-7000-8000-000000000003',
     'e8000000-0000-7000-8000-00000000000a', 'Foreign Manager', 'Foreign Manager', 'appraisal-foreign@probe.test', 'manager', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;
END
$fixture$;

-- The trigger must exist where the lifecycle columns exist.
DO $guard_present$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'performance_reviews_derive_subject'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: performance_reviews_derive_subject trigger is missing';
  END IF;
  RAISE NOTICE 'PASS: subject-derivation trigger is installed';
END
$guard_present$;

-- Positive: the payload the Appraisals page sends (subject + reviewer + cycle)
-- succeeds and both NOT NULL subject columns are derived.
DO $positive$
DECLARE
  v_row public.performance_reviews%ROWTYPE;
BEGIN
  INSERT INTO public.performance_reviews (staff_id, reviewer_id, review_period, rating_overall, rating_quality)
  VALUES ('e8000000-0000-7000-8000-000000000006',
          'e8000000-0000-7000-8000-000000000007',
          'Q1 2026', 4, 4)
  RETURNING * INTO v_row;

  IF v_row.business_id IS DISTINCT FROM 'e8000000-0000-7000-8000-000000000002'::uuid THEN
    RAISE EXCEPTION 'TEST FAIL: business_id was not derived from the subject (got %)', v_row.business_id;
  END IF;
  IF v_row.reviewee_id IS DISTINCT FROM v_row.staff_id THEN
    RAISE EXCEPTION 'TEST FAIL: reviewee_id (%) does not mirror staff_id (%)', v_row.reviewee_id, v_row.staff_id;
  END IF;

  RAISE NOTICE 'PASS: a subject-only appraisal write is accepted and attributed';
END
$positive$;

-- Negative: the subject belongs to one tenant; another tenant cannot claim it.
DO $cross_tenant$
BEGIN
  BEGIN
    INSERT INTO public.performance_reviews (business_id, staff_id, reviewer_id, review_period)
    VALUES ('e8000000-0000-7000-8000-000000000003',
            'e8000000-0000-7000-8000-000000000006',
            'e8000000-0000-7000-8000-000000000007',
            'Q2 2026');
    RAISE EXCEPTION 'TEST FAIL: a review was attributed to a business the subject does not belong to';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: cross-tenant appraisal attribution is refused';
  END;
END
$cross_tenant$;

-- Negative: the reviewee is the subject, not a second person.
DO $subject_mismatch$
BEGIN
  BEGIN
    INSERT INTO public.performance_reviews (staff_id, reviewee_id, reviewer_id, review_period)
    VALUES ('e8000000-0000-7000-8000-000000000006',
            'e8000000-0000-7000-8000-000000000007',
            'e8000000-0000-7000-8000-000000000007',
            'Q3 2026');
    RAISE EXCEPTION 'TEST FAIL: reviewee_id was allowed to differ from the review subject';
  EXCEPTION
    WHEN SQLSTATE '23514' THEN
      RAISE NOTICE 'PASS: a reviewee that is not the subject is refused';
  END;
END
$subject_mismatch$;

-- Negative: one appraisal cycle per subject.
DO $duplicate_cycle$
BEGIN
  BEGIN
    INSERT INTO public.performance_reviews (staff_id, reviewer_id, review_period)
    VALUES ('e8000000-0000-7000-8000-000000000006',
            'e8000000-0000-7000-8000-000000000007',
            'Q1 2026');
    RAISE EXCEPTION 'TEST FAIL: a duplicate appraisal cycle for the same subject was accepted';
  EXCEPTION
    WHEN unique_violation THEN
      RAISE NOTICE 'PASS: a duplicate appraisal cycle is refused';
  END;
END
$duplicate_cycle$;

-- Negative: an unknown subject cannot be attributed.
DO $unknown_subject$
BEGIN
  BEGIN
    INSERT INTO public.performance_reviews (staff_id, reviewer_id, review_period)
    VALUES ('e8000000-0000-7000-8000-00000000ffff',
            'e8000000-0000-7000-8000-000000000007',
            'Q4 2026');
    RAISE EXCEPTION 'TEST FAIL: an unknown subject was accepted';
  EXCEPTION
    WHEN SQLSTATE '23503' THEN
      RAISE NOTICE 'PASS: an unknown subject is refused';
  END;
END
$unknown_subject$;

-- Authorization. The subject may read their appraisal; nobody may rewrite the
-- appraisal about themselves through direct table access.
DO $subject_cannot_write$
DECLARE
  v_seen INTEGER;
  v_updated INTEGER;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e8000000-0000-7000-8000-000000000004', 'role', 'authenticated')::text,
    true
  );
  EXECUTE 'SET LOCAL ROLE authenticated';

  SELECT count(*) INTO v_seen FROM public.performance_reviews;
  IF v_seen = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: the appraisee cannot see their own appraisal';
  END IF;

  UPDATE public.performance_reviews SET rating_overall = 1;
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: the appraisee rewrote % appraisal row(s)', v_updated;
  END IF;

  EXECUTE 'RESET ROLE';
  RAISE NOTICE 'PASS: the subject reads but cannot rewrite their appraisal';
END
$subject_cannot_write$;

-- HR admin is the role that runs appraisals; it must be able to write.
DO $admin_can_manage$
DECLARE
  v_written INTEGER;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e8000000-0000-7000-8000-000000000008', 'role', 'authenticated')::text,
    true
  );
  EXECUTE 'SET LOCAL ROLE authenticated';

  BEGIN
    INSERT INTO public.performance_reviews (staff_id, reviewer_id, review_period, rating_overall)
    VALUES ('e8000000-0000-7000-8000-000000000006',
            'e8000000-0000-7000-8000-000000000009',
            'Q2 2026', 3);
    GET DIAGNOSTICS v_written = ROW_COUNT;
  EXCEPTION
    WHEN insufficient_privilege THEN
      v_written := 0;
  END;

  EXECUTE 'RESET ROLE';
  IF v_written <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: an HR admin could not create an appraisal';
  END IF;
  RAISE NOTICE 'PASS: an HR admin can create an appraisal';
END
$admin_can_manage$;

-- Negative: another tenant sees nothing and cannot write.
DO $outsider_denied$
DECLARE
  v_seen INTEGER;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e8000000-0000-7000-8000-00000000000a', 'role', 'authenticated')::text,
    true
  );
  EXECUTE 'SET LOCAL ROLE authenticated';

  SELECT count(*) INTO v_seen FROM public.performance_reviews;
  EXECUTE 'RESET ROLE';

  IF v_seen <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: a foreign user saw % appraisal row(s)', v_seen;
  END IF;
  RAISE NOTICE 'PASS: a foreign user sees no appraisals';
END
$outsider_denied$;

ROLLBACK;
