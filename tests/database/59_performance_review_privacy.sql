-- Performance reviews are private HR records; writes are guarded and audited.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('59990000-0000-0000-0000-000000000001', 'Performance Privacy Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES
 ('59990000-0000-0000-0000-000000000101', 'Performance Business A', '59990000-0000-0000-0000-000000000001'),
 ('59990000-0000-0000-0000-000000000102', 'Performance Business B', '59990000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email)
VALUES
 ('59990000-0000-0000-0000-000000000201', 'performance-owner@test.invalid'),
 ('59990000-0000-0000-0000-000000000202', 'performance-manager@test.invalid'),
 ('59990000-0000-0000-0000-000000000203', 'performance-employee@test.invalid'),
 ('59990000-0000-0000-0000-000000000204', 'performance-peer@test.invalid'),
 ('59990000-0000-0000-0000-000000000205', 'performance-outsider@test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, active, is_active)
VALUES
 ('59990000-0000-0000-0000-000000000301', '59990000-0000-0000-0000-000000000101', '59990000-0000-0000-0000-000000000201', 'performance-owner@test.invalid', 'Performance Owner', 'Performance Owner', 'owner', 'owner', TRUE, TRUE),
 ('59990000-0000-0000-0000-000000000302', '59990000-0000-0000-0000-000000000101', '59990000-0000-0000-0000-000000000202', 'performance-manager@test.invalid', 'Performance Manager', 'Performance Manager', 'manager', 'staff', TRUE, TRUE),
 ('59990000-0000-0000-0000-000000000303', '59990000-0000-0000-0000-000000000101', '59990000-0000-0000-0000-000000000203', 'performance-employee@test.invalid', 'Performance Employee', 'Performance Employee', 'staff', 'staff', TRUE, TRUE),
 ('59990000-0000-0000-0000-000000000304', '59990000-0000-0000-0000-000000000101', '59990000-0000-0000-0000-000000000204', 'performance-peer@test.invalid', 'Performance Peer', 'Performance Peer', 'staff', 'staff', TRUE, TRUE),
 ('59990000-0000-0000-0000-000000000305', '59990000-0000-0000-0000-000000000102', '59990000-0000-0000-0000-000000000205', 'performance-outsider@test.invalid', 'Performance Outsider', 'Performance Outsider', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.performance_reviews (
 id, business_id, reviewer_id, reviewee_id, review_period, status,
 rating_overall, rating_quality, rating_productivity, rating_communication,
 rating_teamwork, strengths, improvements
) VALUES
 ('59990000-0000-0000-0000-000000000401','59990000-0000-0000-0000-000000000101','59990000-0000-0000-0000-000000000302','59990000-0000-0000-0000-000000000303','2026 Q2','completed',4,4,4,4,4,'Own strengths','Own improvement'),
 ('59990000-0000-0000-0000-000000000402','59990000-0000-0000-0000-000000000101','59990000-0000-0000-0000-000000000302','59990000-0000-0000-0000-000000000303','2026 Q3','manager_review',3,3,3,3,3,'Draft strengths','Draft improvement'),
 ('59990000-0000-0000-0000-000000000403','59990000-0000-0000-0000-000000000101','59990000-0000-0000-0000-000000000302','59990000-0000-0000-0000-000000000304','2026 Q2','completed',4,4,4,4,4,'Peer strengths','Peer improvement'),
 ('59990000-0000-0000-0000-000000000404','59990000-0000-0000-0000-000000000102','59990000-0000-0000-0000-000000000305','59990000-0000-0000-0000-000000000305','2026 Q2','completed',5,5,5,5,5,'Foreign strengths','Foreign improvement')
ON CONFLICT (id) DO NOTHING;

-- A malformed cross-business review must not be stored, even by a trusted writer.
DO $cross_business_review$
BEGIN
  INSERT INTO public.performance_reviews (
    id, business_id, reviewer_id, reviewee_id, review_period, status
  ) VALUES (
    '59990000-0000-0000-0000-000000000405',
    '59990000-0000-0000-0000-000000000101',
    '59990000-0000-0000-0000-000000000302',
    '59990000-0000-0000-0000-000000000305',
    '2026 Q4', 'manager_review'
  );
  RAISE EXCEPTION 'TEST FAIL: cross-business performance review accepted';
EXCEPTION WHEN check_violation THEN
  RAISE NOTICE 'PASS: cross-business review rejected';
END
$cross_business_review$;

SELECT set_config('request.jwt.claims', json_build_object('sub','59990000-0000-0000-0000-000000000203','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $employee_review_privacy$
DECLARE v_own INTEGER; v_draft INTEGER; v_peer INTEGER; v_foreign INTEGER;
BEGIN
  SELECT count(*) INTO v_own FROM public.performance_reviews WHERE id='59990000-0000-0000-0000-000000000401';
  SELECT count(*) INTO v_draft FROM public.performance_reviews WHERE id='59990000-0000-0000-0000-000000000402';
  SELECT count(*) INTO v_peer FROM public.performance_reviews WHERE id='59990000-0000-0000-0000-000000000403';
  SELECT count(*) INTO v_foreign FROM public.performance_reviews WHERE id='59990000-0000-0000-0000-000000000404';
  IF v_own <> 1 OR v_draft <> 1 OR v_peer <> 0 OR v_foreign <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: employee review visibility wrong (own %, draft %, peer %, foreign %)', v_own, v_draft, v_peer, v_foreign;
  END IF;
  BEGIN
    UPDATE public.performance_reviews SET rating_overall = 1
    WHERE id='59990000-0000-0000-0000-000000000401';
    RAISE EXCEPTION 'TEST FAIL: employee edited own performance review';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: employee cannot edit own review';
  END;
  BEGIN
    INSERT INTO public.performance_reviews (
      business_id, reviewer_id, reviewee_id, review_period, status
    ) VALUES (
      '59990000-0000-0000-0000-000000000101',
      '59990000-0000-0000-0000-000000000302',
      '59990000-0000-0000-0000-000000000203',
      '2026 Q4', 'manager_review'
    );
    RAISE EXCEPTION 'TEST FAIL: employee inserted performance review directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct performance review inserts denied';
  END;
  BEGIN
    PERFORM public.save_performance_review(
      '59990000-0000-0000-0000-000000000101', NULL,
      '59990000-0000-0000-0000-000000000304', '2026 Q4',
      4,4,4,4,4,'Goals','Next goals','Strengths','Improvements'
    );
    RAISE EXCEPTION 'TEST FAIL: employee called manager review RPC';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: employee cannot invoke manager review RPC';
  END;
END
$employee_review_privacy$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','59990000-0000-0000-0000-000000000202','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $manager_review_workflow$
DECLARE v_count INTEGER; v_review_id UUID; v_saved public.performance_reviews%ROWTYPE;
BEGIN
  SELECT count(*) INTO v_count FROM public.performance_reviews;
  IF v_count <> 3 THEN
    RAISE EXCEPTION 'TEST FAIL: manager cannot see all and only business A reviews (count %)', v_count;
  END IF;
  BEGIN
    UPDATE public.performance_reviews SET rating_overall = 1
    WHERE id='59990000-0000-0000-0000-000000000401';
    RAISE EXCEPTION 'TEST FAIL: manager edited review directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: manager direct review updates denied';
  END;
  BEGIN
    DELETE FROM public.performance_reviews
    WHERE id='59990000-0000-0000-0000-000000000401';
    RAISE EXCEPTION 'TEST FAIL: manager deleted review directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: manager direct review deletes denied';
  END;

  v_review_id := public.save_performance_review(
    '59990000-0000-0000-0000-000000000101', NULL,
    '59990000-0000-0000-0000-000000000304', '2026 Q4',
    4.5,4,4.5,4,5,'Delivered goals','Next quarter goals','Strong collaboration','Improve prioritization'
  );
  SELECT * INTO v_saved FROM public.performance_reviews WHERE id = v_review_id;
  IF v_saved.business_id <> '59990000-0000-0000-0000-000000000101'
     OR v_saved.staff_id <> '59990000-0000-0000-0000-000000000304'
     OR v_saved.reviewee_id <> '59990000-0000-0000-0000-000000000304'
     OR v_saved.reviewer_id <> '59990000-0000-0000-0000-000000000302'
     OR v_saved.overall_rating <> 4.5
     OR COALESCE(v_saved.ratings->>'teamwork', '') <> '5'
     OR COALESCE(v_saved.areas_for_improvement, '') <> 'Improve prioritization'
     OR COALESCE(v_saved.goals, '') NOT LIKE '%Delivered goals%' THEN
    RAISE EXCEPTION 'TEST FAIL: guarded review save did not bind reviewer, business and canonical ratings';
  END IF;
  PERFORM public.save_performance_review(
    '59990000-0000-0000-0000-000000000101', v_review_id,
    '59990000-0000-0000-0000-000000000304', '2026 Q4',
    4,4,4,4,4,'Goals','Next goals','Strengths','Improvements'
  );
  BEGIN
    PERFORM public.save_performance_review(
      '59990000-0000-0000-0000-000000000101', NULL,
      '59990000-0000-0000-0000-000000000302', '2026 Q4',
      4,4,4,4,4,'Goals','Next goals','Strengths','Improvements'
    );
    RAISE EXCEPTION 'TEST FAIL: manager created a self-review';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: self-review denied';
  END;
  BEGIN
    PERFORM public.save_performance_review(
      '59990000-0000-0000-0000-000000000101', NULL,
      '59990000-0000-0000-0000-000000000305', '2026 Q4',
      4,4,4,4,4,'Goals','Next goals','Strengths','Improvements'
    );
    RAISE EXCEPTION 'TEST FAIL: manager created a cross-business review';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business review denied';
  END;
  BEGIN
    PERFORM public.delete_performance_review('59990000-0000-0000-0000-000000000101', v_review_id);
    RAISE EXCEPTION 'TEST FAIL: manager deleted performance review';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: manager cannot delete performance review';
  END;
END
$manager_review_workflow$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','59990000-0000-0000-0000-000000000205','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $foreign_review_privacy$
BEGIN
  IF (SELECT count(*) FROM public.performance_reviews) <> 1
     OR EXISTS (SELECT 1 FROM public.performance_reviews WHERE business_id='59990000-0000-0000-0000-000000000101') THEN
    RAISE EXCEPTION 'TEST FAIL: foreign employee can read another business performance review';
  END IF;
  RAISE NOTICE 'PASS: foreign employee sees only own business review';
END
$foreign_review_privacy$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','59990000-0000-0000-0000-000000000201','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $owner_review_delete$
DECLARE v_draft UUID;
BEGIN
  SELECT id INTO v_draft FROM public.performance_reviews
  WHERE id='59990000-0000-0000-0000-000000000402';
  PERFORM public.delete_performance_review('59990000-0000-0000-0000-000000000101', v_draft);
  RAISE NOTICE 'PASS: owner can delete a draft review through audited RPC';
END
$owner_review_delete$;
RESET ROLE;

DO $history_survives_delete$
DECLARE v_saved_review UUID; v_change_events INTEGER;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.performance_review_history
    WHERE review_id='59990000-0000-0000-0000-000000000402' AND action='deleted'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: deleted review audit snapshot was lost';
  END IF;
  SELECT id INTO v_saved_review FROM public.performance_reviews
  WHERE staff_id='59990000-0000-0000-0000-000000000304' AND review_period='2026 Q4';
  SELECT count(*) INTO v_change_events FROM public.performance_review_history
  WHERE review_id=v_saved_review AND action IN ('created','updated');
  IF v_change_events <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: create/update audit snapshots missing (count %)', v_change_events;
  END IF;
  IF has_table_privilege('authenticated', 'public.performance_review_history', 'SELECT') THEN
    RAISE EXCEPTION 'TEST FAIL: clients can read internal performance history table directly';
  END IF;
  RAISE NOTICE 'PASS: review deletion retains private audit snapshot';
END
$history_survives_delete$;

ROLLBACK;
