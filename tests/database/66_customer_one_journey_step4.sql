-- Customer One journey, step 4: a brand-new authenticated user creates a
-- business and becomes its owner.
--
-- This is the step that historically blocked onboarding entirely
-- (create_business_and_owner never set organization_id, never inserted
-- staff.email, and its business-created trigger inserted a NULL staff_id).
-- It is re-verified here against the full chain, and it is the first journey
-- step that does not depend on email delivery.
--
-- Executed evidence: tests/database/66_customer_one_journey_step4.sql

\set ON_ERROR_STOP on
DO $j$
DECLARE
  v_user  UUID := '0e660000-0000-4000-8000-000000000001';
  v_n     INT;
  v_res   TEXT;
  v_staff RECORD;
  v_dup   BOOLEAN := false;
BEGIN
  -- self-isolating: the default #general channel references the staff row, so
  -- dependants must go first or a second run fails on the FK.
  DELETE FROM public.channel_members
   WHERE staff_id IN (SELECT id FROM public.staff WHERE user_id = v_user);
  DELETE FROM public.staff WHERE user_id = v_user;
  DELETE FROM auth.users WHERE id = v_user;
  INSERT INTO auth.users (id, email) VALUES (v_user, 'customer-one@example.test');

  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text)::text, false);

  v_res := public.create_business_and_owner(
    p_business_name => 'Customer One Ltd',
    p_industry      => 'Professional Services',
    p_staff_name    => 'Customer One Owner',
    p_job_title     => 'Founder');
  RAISE NOTICE 'STEP4  create_business_and_owner -> %', v_res;

  SELECT * INTO v_staff FROM public.get_current_staff();
  IF NOT FOUND THEN RAISE EXCEPTION 'JOURNEY FAIL: staff row not resolvable'; END IF;
  RAISE NOTICE 'STEP4b staff resolved business=% role=%', v_staff.business_id, v_staff.role;

  SELECT count(*) INTO v_n FROM public.businesses WHERE id = v_staff.business_id;
  IF v_n <> 1 THEN RAISE EXCEPTION 'JOURNEY FAIL: owner cannot see own business (% rows)', v_n; END IF;
  RAISE NOTICE 'STEP4c owner can read own business';

  BEGIN
    v_res := public.create_business_and_owner(p_business_name => 'Duplicate Ltd');
    RAISE EXCEPTION 'JOURNEY FAIL: repeat onboarding created % ', v_res;
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'JOURNEY FAIL%' THEN RAISE; END IF;
    v_dup := true;
    RAISE NOTICE 'STEP4d repeat onboarding refused: %', SQLERRM;
  END;

  SELECT count(*) INTO v_n FROM public.staff WHERE user_id = v_user;
  IF v_n <> 1 THEN RAISE EXCEPTION 'JOURNEY FAIL: % staff rows after repeat attempt', v_n; END IF;

  PERFORM set_config('request.jwt.claims', '', false);
  RAISE NOTICE 'JOURNEY PASS: signup -> business -> owner membership -> visibility -> no duplicate';
END
$j$;
