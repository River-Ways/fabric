-- Performance review actor attribution and acknowledgement must resolve
-- the exact active membership in the review's business.
BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.set_review_user(p_user uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user::text, 'role', 'authenticated')::text,
    true
  );
$$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.set_review_user(uuid) TO authenticated;

INSERT INTO auth.users (id, email) VALUES
  ('a9000000-0000-0000-0000-000000000001', 'review-multi-manager@probe.test'),
  ('a9000000-0000-0000-0000-000000000002', 'review-employee-b@probe.test'),
  ('a9000000-0000-0000-0000-000000000003', 'review-owner-a-staff-b@probe.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('a9001000-0000-0000-0000-000000000001', 'Review business A'),
  ('a9001000-0000-0000-0000-000000000002', 'Review business B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('a9002000-0000-0000-0000-000000000001', 'Review A', 'a9001000-0000-0000-0000-000000000001'),
  ('a9002000-0000-0000-0000-000000000002', 'Review B', 'a9001000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active
) VALUES
  ('a9000000-0000-0000-0000-000000000011', 'a9002000-0000-0000-0000-000000000001', 'a9000000-0000-0000-0000-000000000001', 'Multi Owner A', 'Multi Owner A', 'multi-owner-a@probe.test', 'owner', 'owner', true, true),
  ('a9000000-0000-0000-0000-000000000012', 'a9002000-0000-0000-0000-000000000002', 'a9000000-0000-0000-0000-000000000001', 'Multi Manager B', 'Multi Manager B', 'multi-manager-b@probe.test', 'manager', 'staff', true, true),
  ('a9000000-0000-0000-0000-000000000013', 'a9002000-0000-0000-0000-000000000002', 'a9000000-0000-0000-0000-000000000002', 'Employee B', 'Employee B', 'employee-b@probe.test', 'staff', 'staff', true, true),
  ('a9000000-0000-0000-0000-000000000014', 'a9002000-0000-0000-0000-000000000001', 'a9000000-0000-0000-0000-000000000003', 'Owner A', 'Owner A', 'owner-a@probe.test', 'owner', 'owner', true, true),
  ('a9000000-0000-0000-0000-000000000015', 'a9002000-0000-0000-0000-000000000002', 'a9000000-0000-0000-0000-000000000003', 'Staff B', 'Staff B', 'staff-b@probe.test', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;

-- Owner A / manager B must create and attribute the review using B's identity.
SELECT tests.set_review_user('a9000000-0000-0000-0000-000000000001');
DO $manager$
DECLARE
  v_review_id uuid;
BEGIN
  INSERT INTO public.performance_reviews (
    business_id, staff_id, reviewee_id, reviewer_id, review_type,
    review_period, status, rating_overall
  ) VALUES (
    'a9002000-0000-0000-0000-000000000002',
    'a9000000-0000-0000-0000-000000000013',
    'a9000000-0000-0000-0000-000000000013',
    'a9000000-0000-0000-0000-000000000012',
    'annual', '2026-Q4', 'pending', 4
  ) RETURNING id INTO v_review_id;

  IF NOT EXISTS (
    SELECT 1 FROM public.performance_reviews
    WHERE id = v_review_id
      AND business_id = 'a9002000-0000-0000-0000-000000000002'
      AND created_by = 'a9000000-0000-0000-0000-000000000012'
      AND reviewer_id = 'a9000000-0000-0000-0000-000000000012'
      AND status = 'manager_review'
  ) THEN
    RAISE EXCEPTION 'FAIL: review creation used the wrong business actor';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'a9000000-0000-0000-0000-000000000002', 'role', 'authenticated')::text, true);
  IF COALESCE((public.acknowledge_performance_review(v_review_id, 'Reviewed and acknowledged')->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'FAIL: employee could not acknowledge own review in business B';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.performance_reviews
    WHERE id = v_review_id AND status = 'completed'
      AND reviewee_acknowledged IS TRUE
      AND reviewee_signed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'FAIL: review acknowledgement was not persisted';
  END IF;
END
$manager$;

-- Owner in A but ordinary staff in B must not create B's reviews by borrowing
-- the higher role from the home business.
SELECT tests.set_review_user('a9000000-0000-0000-0000-000000000003');
DO $denied$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    INSERT INTO public.performance_reviews (
      business_id, staff_id, reviewee_id, reviewer_id, review_type,
      review_period, status
    ) VALUES (
      'a9002000-0000-0000-0000-000000000002',
      'a9000000-0000-0000-0000-000000000013',
      'a9000000-0000-0000-0000-000000000013',
      'a9000000-0000-0000-0000-000000000012',
      'annual', '2026-Q4', 'pending'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: owner role from business A authorized review creation in business B';
  END IF;
END
$denied$;

RESET ROLE;
ROLLBACK;
