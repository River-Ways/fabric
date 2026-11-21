-- Recruitment RLS authorization and tenant-integrity regression.
-- Candidate PII must be manager-only; all writes must be authorized in the
-- job's business, and applications cannot be moved between businesses.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('f5000000-0000-7000-8000-000000000001', 'Recruitment RLS Probe')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES
  ('f5000000-0000-7000-8000-000000000002', 'Recruitment A', 'f5000000-0000-7000-8000-000000000001'),
  ('f5000000-0000-7000-8000-000000000003', 'Recruitment B', 'f5000000-0000-7000-8000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email) VALUES
  ('f5000000-0000-7000-8000-000000000004', 'recruitment-owner@probe.test'),
  ('f5000000-0000-7000-8000-000000000005', 'recruitment-manager@probe.test'),
  ('f5000000-0000-7000-8000-000000000006', 'recruitment-staff@probe.test'),
  ('f5000000-0000-7000-8000-000000000007', 'recruitment-teamlead@probe.test'),
  ('f5000000-0000-7000-8000-000000000008', 'recruitment-multi@probe.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active
) VALUES
  ('f5000000-0000-7000-8000-000000000010', 'f5000000-0000-7000-8000-000000000002', 'f5000000-0000-7000-8000-000000000004', 'Owner A', 'Owner A', 'owner-a@probe.test', 'owner', 'owner', true, true),
  ('f5000000-0000-7000-8000-000000000011', 'f5000000-0000-7000-8000-000000000002', 'f5000000-0000-7000-8000-000000000005', 'Manager A', 'Manager A', 'manager-a@probe.test', 'manager', 'staff', true, true),
  ('f5000000-0000-7000-8000-000000000012', 'f5000000-0000-7000-8000-000000000002', 'f5000000-0000-7000-8000-000000000006', 'Staff A', 'Staff A', 'staff-a@probe.test', 'staff', 'staff', true, true),
  ('f5000000-0000-7000-8000-000000000013', 'f5000000-0000-7000-8000-000000000002', 'f5000000-0000-7000-8000-000000000007', 'Lead A', 'Lead A', 'lead-a@probe.test', 'team_lead', 'staff', true, true),
  -- The same actor manages both businesses; application movement must still fail.
  ('f5000000-0000-7000-8000-000000000014', 'f5000000-0000-7000-8000-000000000002', 'f5000000-0000-7000-8000-000000000008', 'Multi A', 'Multi A', 'multi-a@probe.test', 'manager', 'staff', true, true),
  ('f5000000-0000-7000-8000-000000000015', 'f5000000-0000-7000-8000-000000000003', 'f5000000-0000-7000-8000-000000000008', 'Multi B', 'Multi B', 'multi-b@probe.test', 'manager', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.job_postings (id, business_id, title, employment_type, status, created_by)
VALUES
  ('f5000000-0000-7000-8000-000000000020', 'f5000000-0000-7000-8000-000000000002', 'Recruitment A Role', 'full_time', 'open', 'f5000000-0000-7000-8000-000000000010'),
  ('f5000000-0000-7000-8000-000000000021', 'f5000000-0000-7000-8000-000000000003', 'Recruitment B Role', 'full_time', 'open', 'f5000000-0000-7000-8000-000000000015')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.recruitment_stages (id, business_id, name, stage_order)
VALUES
  ('f5000000-0000-7000-8000-000000000030', 'f5000000-0000-7000-8000-000000000002', 'Screening A', 1),
  ('f5000000-0000-7000-8000-000000000031', 'f5000000-0000-7000-8000-000000000003', 'Screening B', 1)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.job_applications (id, job_id, stage_id, full_name, email, status)
VALUES (
  'f5000000-0000-7000-8000-000000000040',
  'f5000000-0000-7000-8000-000000000021',
  'f5000000-0000-7000-8000-000000000031',
  'Private Candidate B', 'candidate-b@probe.test', 'new'
)
ON CONFLICT (id) DO NOTHING;

CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.set_recruitment_user(p_user uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user::text, 'role', 'authenticated')::text, true);
$$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.set_recruitment_user(uuid) TO authenticated;

SET LOCAL ROLE authenticated;

-- Ordinary staff and team leads can see postings but cannot read candidate PII.
SELECT tests.set_recruitment_user('f5000000-0000-7000-8000-000000000006');
DO $staff$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.job_postings
  WHERE id = 'f5000000-0000-7000-8000-000000000020';
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: staff cannot read own-business postings'; END IF;
  SELECT count(*) INTO n FROM public.job_applications
  WHERE id = 'f5000000-0000-7000-8000-000000000040';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff can read candidate PII'; END IF;
  BEGIN
    INSERT INTO public.job_postings (business_id, title, employment_type, created_by)
    VALUES ('f5000000-0000-7000-8000-000000000002', 'Unauthorized role', 'full_time', 'f5000000-0000-7000-8000-000000000012');
    RAISE EXCEPTION 'FAIL: ordinary staff created a posting';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary staff cannot create postings';
  END;
END
$staff$;

SELECT tests.set_recruitment_user('f5000000-0000-7000-8000-000000000007');
DO $lead$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.job_applications
  WHERE id = 'f5000000-0000-7000-8000-000000000040';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: team lead can read candidate PII'; END IF;
END
$lead$;

-- A manager can read and progress candidates in the manager's own business.
SELECT tests.set_recruitment_user('f5000000-0000-7000-8000-000000000005');
DO $manager$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.job_applications
  WHERE id = 'f5000000-0000-7000-8000-000000000040';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: manager A can read business B candidate'; END IF;
  UPDATE public.job_postings SET status = 'closed'
  WHERE id = 'f5000000-0000-7000-8000-000000000020';
  IF NOT FOUND THEN RAISE EXCEPTION 'FAIL: manager cannot update own posting'; END IF;
END
$manager$;

-- Manager B may read and update the B application.
SELECT tests.set_recruitment_user('f5000000-0000-7000-8000-000000000008');
DO $multi$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.job_applications
  WHERE id = 'f5000000-0000-7000-8000-000000000040';
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: manager B cannot read own candidate'; END IF;

  UPDATE public.job_applications
  SET status = 'screening', stage_id = 'f5000000-0000-7000-8000-000000000031'
  WHERE id = 'f5000000-0000-7000-8000-000000000040';
  IF NOT FOUND THEN RAISE EXCEPTION 'FAIL: manager B cannot progress own candidate'; END IF;

  BEGIN
    UPDATE public.job_applications
    SET job_id = 'f5000000-0000-7000-8000-000000000020'
    WHERE id = 'f5000000-0000-7000-8000-000000000040';
    RAISE EXCEPTION 'FAIL: candidate application moved across businesses';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: application cannot move across businesses';
  END;

  BEGIN
    UPDATE public.job_applications
    SET stage_id = 'f5000000-0000-7000-8000-000000000030'
    WHERE id = 'f5000000-0000-7000-8000-000000000040';
    RAISE EXCEPTION 'FAIL: application accepted foreign-business stage';
  EXCEPTION WHEN insufficient_privilege OR check_violation THEN
    RAISE NOTICE 'PASS: application cannot use foreign-business stage';
  END;
END
$multi$;

RESET ROLE;
ROLLBACK;
