-- ===========================================================================
-- Derived payroll-amount confidentiality (issue #1029)
-- ===========================================================================
-- `payroll_runs` is management-only. `scan_exceptions` is SECURITY DEFINER, so
-- it reads payroll_runs as the table owner and used to copy `total_net` into
-- `attention_exceptions.detail`, a feed every member of the business can read.
-- A plain staff member therefore learned a payroll amount through a derived
-- path while a direct payroll_runs read returned nothing.
--
-- Groups:
--   1. The signal survives: the scanner still records a 'people' exception for
--      an unpaid draft run, with the same title and severity as before.
--   2. The amount is gone from the feed for staff, manager and owner alike --
--      no 'totaling', no '500000'.
--   3. Cross-tenant: a member of another business reads none of it.
--   4. The exception is still acknowledged/resolved-able by management, i.e.
--      the row is the same row, not a stripped stub.
--
-- Negative control (GROUP 5): the legacy producer body is replayed through
-- `tests.scan_exceptions_legacy_payroll`, and the suite asserts the amount IS
-- visible to staff. That proves GROUP 2 would fail if the restriction were
-- removed -- a suite that only passes after the change proves nothing.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/51_attention_exceptions_payroll_redaction.sql
-- ===========================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- The pre-#1029 producer body, kept only as the negative control.
CREATE OR REPLACE FUNCTION tests.scan_exceptions_legacy_payroll(p_business_id uuid)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  v_count INTEGER := 0; r RECORD;
BEGIN
  FOR r IN SELECT id, total_net, status FROM public.payroll_runs
    WHERE business_id = p_business_id AND status IN ('draft','calculated') AND total_net > 0
  LOOP
    INSERT INTO public.attention_exceptions
      (business_id, domain, severity, title, detail, entity_type, entity_id, suggested_action)
    VALUES (p_business_id, 'people', 'critical',
      'Payroll not paid', CONCAT('Payroll run ', r.status, ' totaling ', r.total_net, ' is not yet paid'),
      'payroll_run', r.id, 'Approve and fund payroll before the pay date');
    v_count := v_count + 1;
  END LOOP;
  RETURN v_count;
END $$;

-- ---------------------------------------------------------------------------
-- Fixture: business A with owner/staff/manager, business B with its own staff.
-- ---------------------------------------------------------------------------
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('e2000000-0000-0000-0000-00000000000a', 'pa-owner@t.test'),
    ('e2000000-0000-0000-0000-00000000000b', 'pa-staff@t.test'),
    ('e2000000-0000-0000-0000-00000000000c', 'pa-mgr@t.test'),
    ('e2000000-0000-0000-0000-00000000000d', 'pb-staff@t.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('eee20000-0000-0000-0000-00000000000a', 'PA Org'),
    ('eee20000-0000-0000-0000-00000000000b', 'PB Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('e2111111-1111-1111-1111-111111111111', 'PA Biz', 'eee20000-0000-0000-0000-00000000000a'),
    ('e2222222-2222-2222-2222-222222222222', 'PB Biz', 'eee20000-0000-0000-0000-00000000000b')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('e2000000-0000-0000-0000-00000000000a', 'e2111111-1111-1111-1111-111111111111', 'e2000000-0000-0000-0000-00000000000a', 'PA Owner', 'pa-owner@t.test', 'owner', 'owner', true, true),
    ('e2000000-0000-0000-0000-00000000000b', 'e2111111-1111-1111-1111-111111111111', 'e2000000-0000-0000-0000-00000000000b', 'PA Staff', 'pa-staff@t.test', 'staff', 'staff', true, true),
    ('e2000000-0000-0000-0000-00000000000c', 'e2111111-1111-1111-1111-111111111111', 'e2000000-0000-0000-0000-00000000000c', 'PA Manager', 'pa-mgr@t.test', 'manager', 'staff', true, true),
    ('e2000000-0000-0000-0000-00000000000d', 'e2222222-2222-2222-2222-222222222222', 'e2000000-0000-0000-0000-00000000000d', 'PB Staff', 'pb-staff@t.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.payroll_runs (id, business_id, period_start, period_end, status, total_gross, total_deductions, total_net) VALUES
    ('e2a00000-0000-0000-0000-00000000000a', 'e2111111-1111-1111-1111-111111111111', CURRENT_DATE - 30, CURRENT_DATE - 1, 'draft', 520000.00, 20000.00, 500000.00),
    ('e2b00000-0000-0000-0000-00000000000b', 'e2222222-2222-2222-2222-222222222222', CURRENT_DATE - 30, CURRENT_DATE - 1, 'draft', 910000.00, 10000.00, 900000.00)
  ON CONFLICT (id) DO NOTHING;

  DELETE FROM public.attention_exceptions
   WHERE business_id IN ('e2111111-1111-1111-1111-111111111111', 'e2222222-2222-2222-2222-222222222222')
     AND domain = 'people';
END $fixture$;

-- The scanner runs without a JWT (pg_cron), i.e. as service_role.
SET LOCAL ROLE service_role;
SELECT public.scan_exceptions('e2111111-1111-1111-1111-111111111111');
SELECT public.scan_exceptions('e2222222-2222-2222-2222-222222222222');
RESET ROLE;

SET LOCAL ROLE authenticated;

-- ---------------------------------------------------------------------------
-- GROUP 1: the signal survives -- one 'people' exception, still critical.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('e2000000-0000-0000-0000-00000000000b');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.attention_exceptions
    WHERE business_id = 'e2111111-1111-1111-1111-111111111111'
      AND domain = 'people' AND title = 'Payroll not paid' AND severity = 'critical') >= 1,
  'the unpaid-payroll signal is still recorded in the feed');

-- ---------------------------------------------------------------------------
-- GROUP 2: no role sees the amount in the feed.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT count(*) FROM public.attention_exceptions
    WHERE business_id = 'e2111111-1111-1111-1111-111111111111'
      AND domain = 'people'
      AND (detail LIKE '%totaling%' OR detail LIKE '%500000%')) = 0,
  'staff cannot read the payroll amount through attention_exceptions');

SELECT tests.set_user('e2000000-0000-0000-0000-00000000000c');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.attention_exceptions
    WHERE business_id = 'e2111111-1111-1111-1111-111111111111'
      AND domain = 'people'
      AND (detail LIKE '%totaling%' OR detail LIKE '%500000%')) = 0,
  'a manager cannot read the payroll amount through attention_exceptions');

SELECT tests.set_user('e2000000-0000-0000-0000-00000000000a');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.attention_exceptions
    WHERE business_id = 'e2111111-1111-1111-1111-111111111111'
      AND domain = 'people'
      AND (detail LIKE '%totaling%' OR detail LIKE '%500000%')) = 0,
  'the owner cannot read the payroll amount through attention_exceptions either');

-- ---------------------------------------------------------------------------
-- GROUP 3: cross-tenant denial.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('e2000000-0000-0000-0000-00000000000d');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.attention_exceptions
    WHERE business_id = 'e2111111-1111-1111-1111-111111111111') = 0,
  'a member of another business reads none of business A''s exceptions');

-- ---------------------------------------------------------------------------
-- GROUP 4: the row is still a real, actionable feed row.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('e2000000-0000-0000-0000-00000000000a');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.attention_exceptions
    WHERE business_id = 'e2111111-1111-1111-1111-111111111111'
      AND domain = 'people' AND resolved = false
      AND entity_type = 'payroll_run'
      AND suggested_action IS NOT NULL AND detail IS NOT NULL) >= 1,
  'the feed row keeps its pointer, status and suggested action');

RESET ROLE;

-- ---------------------------------------------------------------------------
-- GROUP 5: NEGATIVE CONTROL -- replay the legacy producer. The amount must
-- become readable, proving GROUP 2 detects the disclosure it claims to.
-- ---------------------------------------------------------------------------
DELETE FROM public.attention_exceptions
 WHERE domain = 'people' AND entity_type = 'payroll_run'
   AND business_id = 'e2111111-1111-1111-1111-111111111111';

SELECT tests.scan_exceptions_legacy_payroll('e2111111-1111-1111-1111-111111111111');

SET LOCAL ROLE authenticated;
SELECT tests.set_user('e2000000-0000-0000-0000-00000000000b');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.attention_exceptions
    WHERE business_id = 'e2111111-1111-1111-1111-111111111111'
      AND domain = 'people' AND detail LIKE '%500000%') >= 1,
  'negative control: the legacy producer DOES disclose the amount to staff');
RESET ROLE;

ROLLBACK;
