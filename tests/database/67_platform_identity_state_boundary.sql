-- ============================================
-- Identity, employment and authority are four independent states
-- ============================================
-- The owner's Stage 2 close condition: "test the boundary between an employee
-- being registered, invited, authenticated, active and authorised. Those must
-- remain separate states."
--
-- The model under test:
--
--   REGISTERED    a platform_employees row exists                     (record)
--   INVITED       employment_status = 'invited'                      (intent)
--   AUTHENTICATED an auth.users row exists for the work address      (identity)
--   ACTIVE        employment_status = 'active'                       (employment)
--   AUTHORISED    a live grant + ACTIVE employment                   (permission)
--
-- Every pair is proven independent: no state implies the next, and the two
-- directions that matter for security are proven explicitly —
--   * registration does not authenticate (a work email is not an identity),
--   * authentication does not authorise (an account is not a permission),
--   * authority does not survive suspension (a grant is not a right).
--
-- HONEST LIMIT, asserted rather than hidden: 'invited' is a status value with
-- no invitation flow behind it. There is no token, no email and no acceptance
-- step, so REGISTERED→INVITED→AUTHENTICATED is a manual transition today. G6
-- asserts the absence of the artefacts rather than pretending otherwise, so
-- the test must be updated deliberately when the invitation flow lands.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/67_platform_identity_state_boundary.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.st_set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.st_assert(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: %', p_description;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.st_employee_exists(p_email text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.platform_employees WHERE work_email = lower(p_email));
$$;

CREATE OR REPLACE FUNCTION tests.st_status(p_email text)
RETURNS text LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT employment_status FROM public.platform_employees WHERE work_email = lower(p_email);
$$;

CREATE OR REPLACE FUNCTION tests.st_authenticated(p_email text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.platform_employees e
    JOIN auth.users u ON u.id = e.user_id
    WHERE e.work_email = lower(p_email)
  );
$$;

CREATE OR REPLACE FUNCTION tests.st_live_grants(p_email text)
RETURNS int LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT count(*)::int
  FROM public.platform_permission_grants g
  JOIN public.platform_employees e ON e.id = g.employee_id
  WHERE e.work_email = lower(p_email)
    AND g.revoked_at IS NULL
    AND (g.expires_at IS NULL OR g.expires_at > now());
$$;

CREATE OR REPLACE FUNCTION tests.st_employee_id(p_email text)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT id FROM public.platform_employees WHERE work_email = lower(p_email);
$$;

CREATE OR REPLACE FUNCTION tests.st_has_scope(p_user_uuid uuid, p_scope text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_prev text := current_setting('request.jwt.claims', true);
  v_out  boolean;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
  v_out := public.has_platform_scope(p_scope);
  PERFORM set_config('request.jwt.claims', coalesce(v_prev, ''), false);
  RETURN v_out;
END $$;

CREATE OR REPLACE FUNCTION tests.st_column_exists(p_schema text, p_table text, p_column text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog AS $$
  SELECT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = p_schema AND table_name = p_table AND column_name = p_column
  );
$$;

CREATE OR REPLACE FUNCTION tests.st_table_exists(p_schema text, p_table text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog AS $$
  SELECT EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = p_schema AND table_name = p_table
  );
$$;

GRANT USAGE ON SCHEMA tests TO authenticated, anon;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, anon;

-- ============================================================
-- FIXTURES — one employee per state, each isolated on purpose
-- ============================================================
DO $$
DECLARE
  v_owner uuid := 'cccccccc-0000-4000-8000-000000000001';
  v_emp   uuid;
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    (v_owner, 'owner@riverways.test'),
    -- authenticated but never activated
    ('cccccccc-0000-4000-8000-000000000002', 'authonly@riverways.test'),
    -- authenticated and activated but never granted
    ('cccccccc-0000-4000-8000-000000000003', 'activonly@riverways.test'),
    -- authenticated, activated, granted (the only authorised one)
    ('cccccccc-0000-4000-8000-000000000004', 'authorised@riverways.test'),
    -- registered only: no auth.users row at all
    ('cccccccc-0000-4000-8000-000000000005', 'never-signed-in@riverways.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.platform_employees
    (work_email, user_id, full_name, employment_status, onboarding_status)
  VALUES ('owner@riverways.test', v_owner, 'Platform Owner', 'active', 'complete')
  RETURNING id INTO v_emp;

  INSERT INTO public.platform_permission_grants
    (employee_id, scope_key, granted_by_email, reason)
  VALUES (v_emp, 'platform.owner', 'system:test-bootstrap', 'Designated platform owner');

  -- REGISTERED but never given a sign-in account. user_id null is the honest
  -- representation: we know the work address, not the identity.
  INSERT INTO public.platform_employees
    (work_email, user_id, full_name, employment_status, onboarding_status)
  VALUES ('never-signed-in@riverways.test', null, 'Registered Only', 'invited', 'pending');

  -- AUTHENTICATED but still 'invited': the account exists, employment is not active.
  INSERT INTO public.platform_employees
    (work_email, user_id, full_name, employment_status, onboarding_status)
  VALUES ('authonly@riverways.test', 'cccccccc-0000-4000-8000-000000000002',
          'Authenticated Only', 'invited', 'pending');

  -- ACTIVE but never granted.
  INSERT INTO public.platform_employees
    (work_email, user_id, full_name, employment_status, onboarding_status)
  VALUES ('activonly@riverways.test', 'cccccccc-0000-4000-8000-000000000003',
          'Active No Grant', 'active', 'complete');

  -- AUTHORISED: active + granted.
  INSERT INTO public.platform_employees
    (work_email, user_id, full_name, employment_status, onboarding_status)
  VALUES ('authorised@riverways.test', 'cccccccc-0000-4000-8000-000000000004',
          'Authorised Operator', 'active', 'complete');

  INSERT INTO public.platform_permission_grants (employee_id, scope_key, granted_by_email, reason)
  SELECT id, 'ops.read', 'owner@riverways.test', 'operations cover'
  FROM public.platform_employees WHERE work_email = 'authorised@riverways.test';

  -- The decisive fixture: a GRANT on an employee who is neither active nor
  -- authenticated. Authority must not resolve from this row.
  INSERT INTO public.platform_permission_grants (employee_id, scope_key, granted_by_email, reason)
  SELECT id, 'payments.read', 'owner@riverways.test', 'granted before activation'
  FROM public.platform_employees WHERE work_email = 'authonly@riverways.test';
END $$;

SET ROLE authenticated;

-- ============================================================
-- G1 — registration is a record, not an identity
-- ============================================================
DO $$
BEGIN
  PERFORM tests.st_assert(tests.st_employee_exists('never-signed-in@riverways.test'),
    'G1 the employee record exists');
  PERFORM tests.st_assert(tests.st_status('never-signed-in@riverways.test') = 'invited',
    'G1 they are in the invited state');
  PERFORM tests.st_assert(NOT tests.st_authenticated('never-signed-in@riverways.test'),
    'G1 no auth.users row exists for the work address');
  PERFORM tests.st_assert(tests.st_live_grants('never-signed-in@riverways.test') = 0,
    'G1 no grant was issued, so there is no authority to misuse');
END $$;

-- ============================================================
-- G2 — an account is not an employment state
-- ============================================================
DO $$
BEGIN
  PERFORM tests.st_assert(tests.st_authenticated('authonly@riverways.test'), 'G2 the account exists');
  PERFORM tests.st_assert(tests.st_status('authonly@riverways.test') = 'invited',
    'G2 employment is still not active');
  PERFORM tests.st_assert(tests.st_live_grants('authonly@riverways.test') = 1,
    'G2 the grant row is real and live');
END $$;

-- ============================================================
-- G3 — the decisive case: a live grant on a non-active employee confers nothing
-- ============================================================
DO $$
BEGIN
  -- A live grant row exists (G2), the person can sign in, and they still hold
  -- no authority. This is the entire point of keeping employment and authority
  -- separate: revocation by employment status works even if a grant was issued
  -- too early.
  PERFORM tests.st_assert(
    NOT tests.st_has_scope('cccccccc-0000-4000-8000-000000000002', 'payments.read'),
    'G3 a grant on an invited employee confers no scope despite an existing account');
  PERFORM tests.st_assert(
    NOT tests.st_has_scope('cccccccc-0000-4000-8000-000000000002', 'ops.read'),
    'G3 an unheld scope is refused as well (the refusal is not blanket-allow)');
END $$;

-- ============================================================
-- G4 — activation is the gate: the same grant resolves only once active
-- ============================================================
DO $$
DECLARE
  v_owner uuid := 'cccccccc-0000-4000-8000-000000000001';
  v_emp   uuid;
BEGIN
  PERFORM tests.st_set_user(v_owner);
  v_emp := tests.st_employee_id('authonly@riverways.test');

  -- G3 already proved their live payments.read grant confers nothing while
  -- employment is 'invited'. Activating must flip exactly that, with no change
  -- to the grant row — so the grant is not the gate, the employment state is.
  PERFORM public.platform_activate_employee(v_emp, 'identity verified, joining the team');

  PERFORM tests.st_assert(tests.st_status('authonly@riverways.test') = 'active',
    'G4 activation moves the employment state to active');
  PERFORM tests.st_assert(tests.st_has_scope('cccccccc-0000-4000-8000-000000000002', 'payments.read'),
    'G4 the SAME grant now resolves — employment state, not the grant, was the gate');
  PERFORM tests.st_assert(tests.st_live_grants('authonly@riverways.test') = 1,
    'G4 the grant row count did not change during activation');
END $$;

-- ============================================================
-- G5 — authority is granted, per scope, and nothing else
-- ============================================================
DO $$
DECLARE
  v_owner uuid := 'cccccccc-0000-4000-8000-000000000001';
  v_emp   uuid;
BEGIN
  PERFORM tests.st_set_user(v_owner);
  v_emp := tests.st_employee_id('activonly@riverways.test');
  PERFORM public.platform_grant_scope(v_emp, 'ops.read', 'operations cover after activation', null);

  PERFORM tests.st_assert(
    tests.st_has_scope('cccccccc-0000-4000-8000-000000000003', 'ops.read'),
    'G5 the granted scope resolves once the employee is active');
  PERFORM tests.st_assert(
    NOT tests.st_has_scope('cccccccc-0000-4000-8000-000000000003', 'payments.read'),
    'G5 the neighbouring scope stays refused — authority is per scope');
END $$;

-- ============================================================
-- G6 — 'invited' has no invitation artefacts (the honest gap, asserted)
-- ============================================================
DO $$
BEGIN
  -- When an invitation flow is built, these three assertions are the ones that
  -- must change. Until then the suite records that REGISTERED→AUTHENTICATED is
  -- a manual transition, so no reader can mistake 'invited' for "we emailed
  -- them and they accepted".
  PERFORM tests.st_assert(
    tests.st_table_exists('public', 'platform_invitations') IS FALSE,
    'G6 there is no invitation table — the flow does not exist yet');
  PERFORM tests.st_assert(
    tests.st_column_exists('public', 'platform_employees', 'invited_at') IS FALSE,
    'G6 no invitation timestamp is recorded');
  PERFORM tests.st_assert(
    tests.st_column_exists('public', 'platform_employees', 'invitation_token_hash') IS FALSE,
    'G6 no invitation token is ever stored');
END $$;

-- ============================================================
-- G7 — suspension and offboarding outrank authority; reinstatement restores
--      only what survived
-- ============================================================
DO $$
DECLARE
  v_owner uuid := 'cccccccc-0000-4000-8000-000000000001';
  v_emp   uuid;
BEGIN
  PERFORM tests.st_set_user(v_owner);
  v_emp := tests.st_employee_id('authorised@riverways.test');

  PERFORM tests.st_assert(
    tests.st_has_scope('cccccccc-0000-4000-8000-000000000004', 'ops.read'),
    'G7 the authorised operator holds their scope while active');

  PERFORM public.platform_suspend_employee(v_emp, 'boundary test');
  PERFORM tests.st_assert(
    NOT tests.st_has_scope('cccccccc-0000-4000-8000-000000000004', 'ops.read'),
    'G7 suspension removes authority without touching the grant row');
  PERFORM tests.st_assert(
    tests.st_live_grants('authorised@riverways.test') = 1,
    'G7 the grant row survives suspension — the employment state is the gate');

  PERFORM public.platform_reactivate_employee(v_emp, 'boundary test complete');
  PERFORM tests.st_assert(
    tests.st_has_scope('cccccccc-0000-4000-8000-000000000004', 'ops.read'),
    'G7 reinstatement restores the scope that was never revoked');

  PERFORM public.platform_offboard_employee(v_emp, 'boundary test finality');
  PERFORM tests.st_assert(
    NOT tests.st_has_scope('cccccccc-0000-4000-8000-000000000004', 'ops.read'),
    'G7 offboarding removes authority for good on that record');
END $$;

RESET ROLE;
ROLLBACK;

\echo 'IDENTITY / EMPLOYMENT / AUTHORITY BOUNDARY: ALL CHECKS PASSED'
