-- Recruitment content is business-visible; applicant PII and workflow writes are HR-only.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('61110000-0000-0000-0000-000000000001', 'Recruitment Privacy Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES
 ('61110000-0000-0000-0000-000000000101', 'Recruitment Business A', '61110000-0000-0000-0000-000000000001'),
 ('61110000-0000-0000-0000-000000000102', 'Recruitment Business B', '61110000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email)
VALUES
 ('61110000-0000-0000-0000-000000000201', 'recruitment-owner@test.invalid'),
 ('61110000-0000-0000-0000-000000000202', 'recruitment-manager@test.invalid'),
 ('61110000-0000-0000-0000-000000000203', 'recruitment-staff@test.invalid'),
 ('61110000-0000-0000-0000-000000000204', 'recruitment-foreign-manager@test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, active, is_active)
VALUES
 ('61110000-0000-0000-0000-000000000301', '61110000-0000-0000-0000-000000000101', '61110000-0000-0000-0000-000000000201', 'recruitment-owner@test.invalid', 'Recruitment Owner', 'Recruitment Owner', 'owner', 'owner', TRUE, TRUE),
 ('61110000-0000-0000-0000-000000000302', '61110000-0000-0000-0000-000000000101', '61110000-0000-0000-0000-000000000202', 'recruitment-manager@test.invalid', 'Recruitment Manager', 'Recruitment Manager', 'manager', 'staff', TRUE, TRUE),
 ('61110000-0000-0000-0000-000000000303', '61110000-0000-0000-0000-000000000101', '61110000-0000-0000-0000-000000000203', 'recruitment-staff@test.invalid', 'Recruitment Staff', 'Recruitment Staff', 'staff', 'staff', TRUE, TRUE),
 ('61110000-0000-0000-0000-000000000304', '61110000-0000-0000-0000-000000000102', '61110000-0000-0000-0000-000000000204', 'recruitment-foreign-manager@test.invalid', 'Foreign Recruitment Manager', 'Foreign Recruitment Manager', 'manager', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.recruitment_stages (id, business_id, name, stage_order)
VALUES
 ('61110000-0000-0000-0000-000000000401','61110000-0000-0000-0000-000000000101','Screening',1),
 ('61110000-0000-0000-0000-000000000402','61110000-0000-0000-0000-000000000102','Screening',1)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.job_postings (
 id, business_id, title, employment_type, description, requirements, status, created_by
) VALUES
 ('61110000-0000-0000-0000-000000000501','61110000-0000-0000-0000-000000000101','Business A Role','full_time','A detailed role description long enough to publish.','Relevant experience','open','61110000-0000-0000-0000-000000000301'),
 ('61110000-0000-0000-0000-000000000502','61110000-0000-0000-0000-000000000102','Business B Role','full_time','A separate business role description.','Relevant experience','open','61110000-0000-0000-0000-000000000304'),
 ('61110000-0000-0000-0000-000000000503','61110000-0000-0000-0000-000000000101','Closed Role With Applicant','contract','A closed role with a retained candidate record.','Relevant experience','closed','61110000-0000-0000-0000-000000000301')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.job_applications (
 id, job_id, stage_id, full_name, email, phone, cv_url, cover_letter, status
) VALUES
 ('61110000-0000-0000-0000-000000000601','61110000-0000-0000-0000-000000000501','61110000-0000-0000-0000-000000000401','Candidate A','candidate-a@test.invalid','+10000000001','https://private.test/cv-a','Candidate cover letter','new'),
 ('61110000-0000-0000-0000-000000000602','61110000-0000-0000-0000-000000000502','61110000-0000-0000-0000-000000000402','Candidate B','candidate-b@test.invalid','+10000000002','https://private.test/cv-b','Foreign candidate letter','new'),
 ('61110000-0000-0000-0000-000000000603','61110000-0000-0000-0000-000000000503','61110000-0000-0000-0000-000000000401','Candidate C','candidate-c@test.invalid','+10000000003','https://private.test/cv-c','Retained candidate letter','new')
ON CONFLICT (id) DO NOTHING;

SELECT set_config('request.jwt.claims', json_build_object('sub','61110000-0000-0000-0000-000000000203','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $staff_recruitment_visibility$
BEGIN
  IF (SELECT count(*) FROM public.job_postings) <> 2
     OR (SELECT count(*) FROM public.recruitment_stages) <> 1
     OR (SELECT count(*) FROM public.job_applications) <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff recruitment visibility wrong';
  END IF;
  BEGIN
    UPDATE public.job_postings SET title='Tampered title'
    WHERE id='61110000-0000-0000-0000-000000000501';
    RAISE EXCEPTION 'TEST FAIL: ordinary staff edited job posting';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary staff cannot edit postings';
  END;
  BEGIN
    INSERT INTO public.job_postings (business_id,title,employment_type,status)
    VALUES ('61110000-0000-0000-0000-000000000101','Unauthorized role','full_time','open');
    RAISE EXCEPTION 'TEST FAIL: ordinary staff inserted a job posting';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct job posting inserts denied';
  END;
  BEGIN
    UPDATE public.job_applications SET status='hired'
    WHERE id='61110000-0000-0000-0000-000000000601';
    RAISE EXCEPTION 'TEST FAIL: ordinary staff changed applicant status';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary staff cannot change applicant status';
  END;
END
$staff_recruitment_visibility$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','61110000-0000-0000-0000-000000000204','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $foreign_recruitment_visibility$
BEGIN
  IF (SELECT count(*) FROM public.job_postings) <> 1
     OR (SELECT count(*) FROM public.job_applications) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: foreign manager recruitment tenant scope wrong';
  END IF;
  RAISE NOTICE 'PASS: recruitment managers see only their own business';
END
$foreign_recruitment_visibility$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','61110000-0000-0000-0000-000000000202','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $manager_recruitment_workflow$
DECLARE v_posting UUID; v_delete_posting UUID; v_status TEXT;
BEGIN
  IF (SELECT count(*) FROM public.job_postings) <> 2
     OR (SELECT count(*) FROM public.job_applications) <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: manager recruitment visibility wrong';
  END IF;
  BEGIN
    UPDATE public.job_applications SET status='hired'
    WHERE id='61110000-0000-0000-0000-000000000601';
    RAISE EXCEPTION 'TEST FAIL: manager updated candidate status directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: manager must use application status RPC';
  END;

  v_posting := public.save_job_posting(
    '61110000-0000-0000-0000-000000000101', NULL,
    'New guarded role','Engineering','Remote','full_time',
    'A sufficiently detailed role description for the public posting.',
    'Strong experience required','Competitive range'
  );
  SELECT status INTO v_status FROM public.job_postings WHERE id=v_posting;
  IF v_status <> 'draft' THEN
    RAISE EXCEPTION 'TEST FAIL: new job posting must begin as draft';
  END IF;
  PERFORM public.save_job_posting(
    '61110000-0000-0000-0000-000000000101', v_posting,
    'Updated guarded role','Engineering','Hybrid','full_time',
    'An updated detailed role description for publication.',
    'Strong experience required','Competitive range'
  );
  PERFORM public.transition_job_posting('61110000-0000-0000-0000-000000000101',v_posting,'open');
  PERFORM public.transition_job_posting('61110000-0000-0000-0000-000000000101',v_posting,'closed');
  PERFORM public.transition_job_posting('61110000-0000-0000-0000-000000000101',v_posting,'open');

  BEGIN
    PERFORM public.transition_job_posting('61110000-0000-0000-0000-000000000101','61110000-0000-0000-0000-000000000501','filled');
    RAISE EXCEPTION 'TEST FAIL: posting marked filled without a hired candidate';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: posting cannot be marked filled without a hire';
  END;

  BEGIN
    PERFORM public.update_job_application_status('61110000-0000-0000-0000-000000000101','61110000-0000-0000-0000-000000000601','hired');
    RAISE EXCEPTION 'TEST FAIL: invalid new-to-hired transition accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: invalid applicant transition rejected';
  END;
  PERFORM public.update_job_application_status('61110000-0000-0000-0000-000000000101','61110000-0000-0000-0000-000000000601','screening');
  PERFORM public.update_job_application_status('61110000-0000-0000-0000-000000000101','61110000-0000-0000-0000-000000000601','interview');
  PERFORM public.update_job_application_status('61110000-0000-0000-0000-000000000101','61110000-0000-0000-0000-000000000601','offer');
  PERFORM public.update_job_application_status('61110000-0000-0000-0000-000000000101','61110000-0000-0000-0000-000000000601','hired');
  PERFORM public.transition_job_posting('61110000-0000-0000-0000-000000000101',v_posting,'filled');

  v_delete_posting := public.save_job_posting(
    '61110000-0000-0000-0000-000000000101', NULL,
    'Draft to remove','Operations','On-site','contract',
    'A draft role description that is not yet public.',
    'Basic requirements',''
  );
  BEGIN
    PERFORM public.delete_job_posting('61110000-0000-0000-0000-000000000101',v_delete_posting);
    RAISE EXCEPTION 'TEST FAIL: manager deleted posting';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: manager cannot delete postings';
  END;
  BEGIN
    PERFORM public.update_job_application_status('61110000-0000-0000-0000-000000000102','61110000-0000-0000-0000-000000000601','screening');
    RAISE EXCEPTION 'TEST FAIL: cross-business application update accepted';
  EXCEPTION WHEN insufficient_privilege OR no_data_found THEN
    RAISE NOTICE 'PASS: cross-business application update rejected';
  END;
END
$manager_recruitment_workflow$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','61110000-0000-0000-0000-000000000201','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $owner_recruitment_delete$
DECLARE v_delete_posting UUID;
BEGIN
  v_delete_posting := public.save_job_posting(
    '61110000-0000-0000-0000-000000000101', NULL,
    'Owner draft','Operations','On-site','contract',
    'A draft role description that is not yet public.',
    'Basic requirements',''
  );
  PERFORM public.delete_job_posting('61110000-0000-0000-0000-000000000101',v_delete_posting);
  BEGIN
    PERFORM public.delete_job_posting('61110000-0000-0000-0000-000000000101','61110000-0000-0000-0000-000000000503');
    RAISE EXCEPTION 'TEST FAIL: posting with applications was deleted';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: posting with applications cannot be deleted';
  END;
END
$owner_recruitment_delete$;
RESET ROLE;

DO $recruitment_audit$
BEGIN
  IF (SELECT count(*) FROM public.job_posting_actions WHERE action='created') < 3
     OR (SELECT count(*) FROM public.job_posting_actions WHERE action='status_changed') < 4
     OR (SELECT count(*) FROM public.job_application_actions WHERE action='status_changed') <> 4 THEN
    RAISE EXCEPTION 'TEST FAIL: recruitment workflow audit is incomplete';
  END IF;
  IF has_table_privilege('authenticated','public.job_posting_actions','SELECT')
     OR has_table_privilege('authenticated','public.job_application_actions','SELECT') THEN
    RAISE EXCEPTION 'TEST FAIL: recruitment audit tables are directly readable';
  END IF;
  RAISE NOTICE 'PASS: recruitment transitions are audited privately';
END
$recruitment_audit$;

ROLLBACK;
