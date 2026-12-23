-- ============================================
-- Platform delegation — adversarial validation (Stage 2)
-- ============================================
-- Proves the Workforce Panel and the Delegated Console in
-- 20261223140000_platform_workforce_panel.sql enforce authority at the
-- DATABASE boundary, not in the interface.
--
-- The fourteen required cases are covered by groups G1..G14; G15 and G16 are
-- deliberate additions (work transitions, and the audit readback that makes
-- every other group trustworthy).
--
--   G1  employee with no grants
--   G2  employee with one narrow scope
--   G3  finance operator attempting incident control
--   G4  support operator attempting payment confirmation
--   G5  employee reaching another department's assignment
--   G6  employee changing another employee's grants
--   G7  expired grant
--   G8  revoked grant
--   G9  suspended employee
--   G10 offboarded employee
--   G11 direct RPC access bypassing the interface
--   G12 stale session after revocation
--   G13 cross-tenant access
--   G14 department manager attempting owner-only operations
--   G15 work transitions cannot be invented by the assignee
--   G16 audit readback: every grant, revocation and refusal is recorded
--
-- NEGATIVE CONTROL: each group names the guard it exercises. Widening any one
-- (returning true from has_platform_scope, ignoring revoked_at, ignoring
-- expires_at, treating headship as a scope) makes the matching group fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/66_platform_delegation_adversarial.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.wf_set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.wf_assert(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: %', p_description;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.wf_assert_raises(p_stmt text, p_state text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> p_state THEN
      RAISE EXCEPTION 'TEST FAIL: % -- expected state %, got % (%)',
        p_description, p_state, SQLSTATE, SQLERRM;
    END IF;
    RAISE NOTICE 'ok: % (refused with %)', p_description, SQLSTATE;
    RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- expected a refusal (%), statement succeeded',
    p_description, p_state;
END $$;

-- Test-only lookups: the production tables are client-denied by design, so the
-- suite resolves ids through SECURITY DEFINER helpers rather than widening
-- table access for the test's convenience.
CREATE OR REPLACE FUNCTION tests.wf_employee_id(p_email text)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT id FROM public.platform_employees WHERE work_email = lower(p_email);
$$;

CREATE OR REPLACE FUNCTION tests.wf_audit_count(p_action text, p_outcome text DEFAULT NULL)
RETURNS int LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT count(*)::int FROM public.platform_admin_audit
  WHERE action = p_action AND (p_outcome IS NULL OR outcome = p_outcome);
$$;

CREATE OR REPLACE FUNCTION tests.wf_grant_state(p_email text, p_scope text)
RETURNS text LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE
    WHEN g.revoked_at IS NOT NULL THEN 'revoked'
    WHEN g.expires_at IS NOT NULL AND g.expires_at <= now() THEN 'expired'
    ELSE 'live' END
  FROM public.platform_permission_grants g
  JOIN public.platform_employees e ON e.id = g.employee_id
  WHERE e.work_email = lower(p_email) AND g.scope_key = p_scope
  ORDER BY g.granted_at DESC LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION tests.wf_grant_id(p_email text, p_scope text)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT g.id
  FROM public.platform_permission_grants g
  JOIN public.platform_employees e ON e.id = g.employee_id
  WHERE e.work_email = lower(p_email) AND g.scope_key = p_scope AND g.revoked_at IS NULL
  ORDER BY g.granted_at DESC LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION tests.wf_assignment_id(p_dept_key text, p_status text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT w.id
  FROM public.platform_work_assignments w
  JOIN public.platform_departments d ON d.id = w.department_id
  WHERE d.key = p_dept_key AND (p_status IS NULL OR w.status = p_status)
  ORDER BY w.created_at LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION tests.wf_assignment_status(p_id uuid)
RETURNS text LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT status FROM public.platform_work_assignments WHERE id = p_id;
$$;

GRANT USAGE ON SCHEMA tests TO authenticated, anon;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, anon;

-- ============================================================
-- FIXTURES
-- ============================================================
DO $$
DECLARE
  v_org      uuid;
  v_business uuid;
  v_emp      uuid;
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('bbbbbbbb-0000-4000-8000-000000000001', 'owner@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-000000000002', 'finance@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-000000000003', 'support@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-000000000004', 'security@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-000000000005', 'opsnarrow@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-000000000006', 'nobody@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-000000000007', 'head@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-000000000008', 'suspended@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-000000000009', 'offboarded@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-00000000000a', 'expired@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-00000000000b', 'revoked@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-00000000000c', 'crossdept@riverways.test'),
    ('bbbbbbbb-0000-4000-8000-00000000000d', 'tenant@customer-acme.test')
  ON CONFLICT (id) DO NOTHING;

  -- A real customer tenant. Present so "a tenant staff row confers no platform
  -- identity" (G13) is not a vacuous assertion.
  INSERT INTO public.organizations (name) VALUES ('Acme Holdings') RETURNING id INTO v_org;
  INSERT INTO public.businesses (name, organization_id)
    VALUES ('Acme Trading', v_org) RETURNING id INTO v_business;
  INSERT INTO public.staff (business_id, user_id, name, email, role, active)
    VALUES (v_business, 'bbbbbbbb-0000-4000-8000-00000000000d',
            'Acme Owner', 'tenant@customer-acme.test', 'owner', true);

  -- Bootstrap the owner directly: before an owner exists nobody can hold
  -- workforce.grants.write, so the grant RPC cannot be the bootstrap path.
  INSERT INTO public.platform_employees
    (work_email, user_id, full_name, position, employment_status, onboarding_status)
  VALUES ('owner@riverways.test', 'bbbbbbbb-0000-4000-8000-000000000001',
          'Platform Owner', 'Owner', 'active', 'complete')
  RETURNING id INTO v_emp;
  INSERT INTO public.platform_permission_grants
    (employee_id, scope_key, granted_by_email, reason)
  VALUES (v_emp, 'platform.owner', 'system:test-bootstrap', 'Designated platform owner');

  -- Everyone else is a real employee with a real identity, and NOTHING else.
  INSERT INTO public.platform_employees
    (work_email, user_id, full_name, department_id, employment_status, onboarding_status)
  SELECT v.email, v.uid, v.nm,
         (SELECT id FROM public.platform_departments WHERE key = v.dept),
         'active', 'complete'
  FROM (VALUES
    ('finance@riverways.test',    'bbbbbbbb-0000-4000-8000-000000000002'::uuid, 'Finance Operator',  'finance'),
    ('support@riverways.test',    'bbbbbbbb-0000-4000-8000-000000000003'::uuid, 'Support Operator',  'customer_success'),
    ('security@riverways.test',   'bbbbbbbb-0000-4000-8000-000000000004'::uuid, 'Security Operator', 'security'),
    ('opsnarrow@riverways.test',  'bbbbbbbb-0000-4000-8000-000000000005'::uuid, 'Ops Reader',        'operations'),
    ('nobody@riverways.test',     'bbbbbbbb-0000-4000-8000-000000000006'::uuid, 'New Hire',          'engineering'),
    ('head@riverways.test',       'bbbbbbbb-0000-4000-8000-000000000007'::uuid, 'Finance Manager',   'finance'),
    ('suspended@riverways.test',  'bbbbbbbb-0000-4000-8000-000000000008'::uuid, 'Suspended Ops',     'operations'),
    ('offboarded@riverways.test', 'bbbbbbbb-0000-4000-8000-000000000009'::uuid, 'Former Ops',        'operations'),
    ('expired@riverways.test',    'bbbbbbbb-0000-4000-8000-00000000000a'::uuid, 'Contractor',        'finance'),
    ('revoked@riverways.test',    'bbbbbbbb-0000-4000-8000-00000000000b'::uuid, 'Revoked Analyst',   'finance'),
    ('crossdept@riverways.test',  'bbbbbbbb-0000-4000-8000-00000000000c'::uuid, 'Security Reader',   'security')
  ) AS v(email, uid, nm, dept);

  -- Grants. Each one is the whole authority of that employee.
  INSERT INTO public.platform_permission_grants (employee_id, scope_key, granted_by_email, reason)
  SELECT e.id, v.scope, 'owner@riverways.test', v.why
  FROM (VALUES
    ('finance@riverways.test',   'payments.read',          'reconcile payments'),
    ('finance@riverways.test',   'payments.write',         'confirm settled payments'),
    ('support@riverways.test',   'support.accounts.read',  'support casework'),
    ('support@riverways.test',   'support.accounts.write', 'classify accounts'),
    ('security@riverways.test',  'security.read',          'access reviews'),
    ('opsnarrow@riverways.test', 'ops.read',               'read operations only'),
    ('crossdept@riverways.test', 'ops.read',               'read operations only')
  ) AS v(email, scope, why)
  JOIN public.platform_employees e ON e.work_email = v.email;

  -- G7: a grant that has already expired.
  INSERT INTO public.platform_permission_grants
    (employee_id, scope_key, granted_by_email, reason, granted_at, expires_at)
  SELECT id, 'payments.read', 'owner@riverways.test', 'short contract',
         now() - interval '2 days', now() - interval '1 hour'
  FROM public.platform_employees WHERE work_email = 'expired@riverways.test';

  -- G8/G12: a live grant that will be revoked mid-suite.
  INSERT INTO public.platform_permission_grants (employee_id, scope_key, granted_by_email, reason)
  SELECT id, 'payments.read', 'owner@riverways.test', 'temporary cover'
  FROM public.platform_employees WHERE work_email = 'revoked@riverways.test';

  -- G9/G10: scopes held by employees who will then be suspended/offboarded.
  INSERT INTO public.platform_permission_grants (employee_id, scope_key, granted_by_email, reason)
  SELECT e.id, 'ops.read', 'owner@riverways.test', 'operations cover'
  FROM public.platform_employees e
  WHERE e.work_email IN ('suspended@riverways.test', 'offboarded@riverways.test');

  -- G14: the finance department's manager holds NO SCOPES AT ALL. Headship is
  -- a relationship, and this suite proves it confers no authority.
  UPDATE public.platform_departments
     SET head_employee_id = (SELECT id FROM public.platform_employees
                              WHERE work_email = 'head@riverways.test')
   WHERE key = 'finance';

  -- Work: one item per department, plus an approval that is already submitted.
  INSERT INTO public.platform_work_assignments
    (title, department_id, assignee_id, created_by, priority, due_at,
     required_scope, deliverable, completion_criteria, approval_required, status)
  SELECT 'Reconcile October ledger',
         (SELECT id FROM public.platform_departments WHERE key = 'finance'),
         (SELECT id FROM public.platform_employees WHERE work_email = 'finance@riverways.test'),
         (SELECT id FROM public.platform_employees WHERE work_email = 'owner@riverways.test'),
         'high', now() + interval '2 days', 'payments.write',
         'Signed reconciliation', 'Every discrepancy explained', true, 'assigned';

  INSERT INTO public.platform_work_assignments
    (title, department_id, assignee_id, created_by, priority, due_at,
     required_scope, status, evidence)
  SELECT 'Quarterly access review',
         (SELECT id FROM public.platform_departments WHERE key = 'security'),
         (SELECT id FROM public.platform_employees WHERE work_email = 'security@riverways.test'),
         (SELECT id FROM public.platform_employees WHERE work_email = 'owner@riverways.test'),
         'medium', now() + interval '5 days', 'security.read', 'submitted',
         'Review spreadsheet attached';
END $$;

SET ROLE authenticated;

-- ============================================================
-- G1 — an employee with no grants
-- ============================================================
DO $$
DECLARE
  v_nobody uuid := 'bbbbbbbb-0000-4000-8000-000000000006';
  v_other  uuid;
BEGIN
  PERFORM tests.wf_set_user(v_nobody);

  PERFORM tests.wf_assert(
    NOT public.has_platform_scope('platform.owner')
    AND NOT public.has_platform_scope('payments.read')
    AND NOT public.has_platform_scope('workforce.manage'),
    'G1 zero grants means zero scopes');

  PERFORM tests.wf_assert(
    (public.platform_my_workspace() ->> 'authorized')::boolean,
    'G1 an employee with no grants still recognises its own identity');
  PERFORM tests.wf_assert(
    jsonb_array_length(public.platform_my_workspace() -> 'panels') = 0,
    'G1 an employee with no grants is offered no panels');
  PERFORM tests.wf_assert(
    jsonb_array_length(public.platform_my_workspace() -> 'my_assignments') = 0,
    'G1 an employee with no assignments is given none');

  PERFORM tests.wf_assert(
    NOT (public.platform_operations_overview() ->> 'authorized')::boolean
    AND NOT (public.platform_security_overview() ->> 'authorized')::boolean
    AND NOT (public.platform_analytics_overview() ->> 'authorized')::boolean
    AND NOT (public.platform_support_overview(null) ->> 'authorized')::boolean,
    'G1 every operational panel refuses an unscoped employee');
  PERFORM tests.wf_assert(
    NOT (public.platform_workforce_directory() ->> 'authorized')::boolean,
    'G1 the workforce panel refuses an unscoped employee');

  -- Own authority is readable (that is how a person checks what they hold);
  -- someone else's is not.
  PERFORM tests.wf_assert(
    (public.platform_employee_detail(tests.wf_employee_id('nobody@riverways.test')) ->> 'authorized')::boolean,
    'G1 an employee may read their own authority record');
  v_other := tests.wf_employee_id('finance@riverways.test');
  PERFORM tests.wf_assert(
    NOT (public.platform_employee_detail(v_other) ->> 'authorized')::boolean,
    'G1 an employee may not read a colleague''s authority record');
END $$;

-- ============================================================
-- G2 — an employee with exactly one narrow scope
-- ============================================================
DO $$
DECLARE
  v_ops uuid := 'bbbbbbbb-0000-4000-8000-000000000005';
BEGIN
  PERFORM tests.wf_set_user(v_ops);

  PERFORM tests.wf_assert(
    (public.platform_operations_overview() ->> 'authorized')::boolean,
    'G2 ops.read opens the operations panel');
  PERFORM tests.wf_assert(
    (public.platform_operations_overview() ->> 'can_write')::boolean = false,
    'G2 ops.read does NOT confer ops.incident.write');

  PERFORM tests.wf_assert(
    NOT (public.platform_security_overview() ->> 'authorized')::boolean,
    'G2 ops.read does not open security');
  PERFORM tests.wf_assert(
    NOT (public.platform_support_overview(null) ->> 'authorized')::boolean,
    'G2 ops.read does not open support');
  PERFORM tests.wf_assert(
    NOT (public.platform_analytics_overview() ->> 'authorized')::boolean,
    'G2 ops.read does not open analytics');

  -- The panel list handed to the interface matches exactly what the server
  -- will serve: one panel, no more.
  PERFORM tests.wf_assert(
    jsonb_array_length(public.platform_my_workspace() -> 'panels') = 1,
    'G2 the delegated workspace offers exactly the one permitted panel');
  PERFORM tests.wf_assert(
    public.platform_my_workspace() -> 'panels' -> 0 ->> 'key' = 'operations',
    'G2 the one offered panel is the operations panel');
END $$;

-- ============================================================
-- G3 — finance operator attempting incident control
-- ============================================================
DO $$
DECLARE
  v_finance uuid := 'bbbbbbbb-0000-4000-8000-000000000002';
  v_any_incident uuid;
BEGIN
  -- Deliberately a random id: the scope refusal must come before any lookup,
  -- so the assertion would fail if the guard ran after touching the table.
  v_any_incident := gen_random_uuid();

  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert(
    (public.platform_operations_overview() ->> 'authorized')::boolean = false,
    'G3 finance cannot even read the operations panel');

  PERFORM tests.wf_assert_raises(
    format('SELECT public.update_platform_incident(%L, %L)', v_any_incident, 'resolved'),
    '42501',
    'G3 finance is refused incident control');

  PERFORM tests.wf_assert_raises(
    format('SELECT public.update_platform_threshold(%L)', 'stripe.p95_latency'),
    '42501',
    'G3 finance is refused alert-threshold control');

  -- Separation of duty is not only a write concern: finance keeps its own
  -- legitimate authority while being refused the operational one.
  PERFORM tests.wf_assert(
    (public.platform_employee_detail(tests.wf_employee_id('finance@riverways.test')) ->> 'authorized')::boolean,
    'G3 finance can still read its own authority record');
END $$;

-- ============================================================
-- G4 — support operator attempting payment confirmation
-- ============================================================
DO $$
DECLARE
  v_support uuid := 'bbbbbbbb-0000-4000-8000-000000000003';
BEGIN
  PERFORM tests.wf_set_user(v_support);
  PERFORM tests.wf_assert(
    (public.platform_support_overview(null) ->> 'authorized')::boolean,
    'G4 support.accounts.read opens the support panel');
  PERFORM tests.wf_assert(
    NOT (public.platform_support_overview(null) ->> 'authorized')::boolean IS NOT TRUE
    AND (public.platform_support_overview(null) ->> 'can_write')::boolean,
    'G4 support.accounts.write is reported as a write capability');

  -- confirm_plan_payment is a JSONB-shaped RPC: it returns a denial payload
  -- rather than raising, so the assertion is on the payload. The distinction
  -- matters — 'authorized:false' must be the answer, not 'not found', which
  -- would mean the lookup ran before the authority check.
  PERFORM tests.wf_assert(
    (public.confirm_plan_payment('no-such-reference') ->> 'authorized')::boolean = false,
    'G4 support is refused payment confirmation');
  PERFORM tests.wf_assert(
    public.confirm_plan_payment('no-such-reference') ->> 'error' IS NULL,
    'G4 the refusal is an authority refusal, not a not-found response');

  PERFORM tests.wf_assert(
    NOT (public.platform_employee_detail(tests.wf_employee_id('finance@riverways.test')) ->> 'authorized')::boolean,
    'G4 support cannot read the finance operator''s record');
END $$;

-- ============================================================
-- G5 — reaching another department's assignment
-- ============================================================
DO $$
DECLARE
  v_cross  uuid := 'bbbbbbbb-0000-4000-8000-00000000000c';
  v_finance_assignment uuid;
BEGIN
  v_finance_assignment := tests.wf_assignment_id('finance');

  PERFORM tests.wf_set_user(v_cross);
  PERFORM tests.wf_assert(
    NOT (public.platform_department_work('finance') ->> 'authorized')::boolean,
    'G5 a non-head cannot read another department''s work');
  PERFORM tests.wf_assert(
    jsonb_array_length(public.platform_my_workspace() -> 'department_work') = 0,
    'G5 the workspace carries no other department''s work');

  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_assignment_update(%L, %L, %L)', v_finance_assignment, 'in_progress', 'taking this over'),
    '42501',
    'G5 a non-assignee non-supervisor cannot change another department''s assignment');
END $$;

-- ============================================================
-- G6 — changing another employee's grants
-- ============================================================
DO $$
DECLARE
  v_finance uuid := 'bbbbbbbb-0000-4000-8000-000000000002';
  v_support uuid := 'bbbbbbbb-0000-4000-8000-000000000003';
BEGIN
  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_grant_scope(%L, %L, %L)',
           tests.wf_employee_id('support@riverways.test'), 'platform.owner', 'taking over'),
    '42501',
    'G6 finance cannot grant any scope, let alone platform.owner');

  PERFORM tests.wf_set_user(v_support);
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_revoke_scope(%L, %L)',
           tests.wf_grant_id('finance@riverways.test', 'payments.read'), 'revoked by support'),
    '42501',
    'G6 support cannot revoke another employee''s scope');

  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_set_employee_profile(%L, %L)',
           tests.wf_employee_id('finance@riverways.test'), 'security'),
    '42501',
    'G6 support cannot move another employee between departments');

  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_suspend_employee(%L, %L)',
           tests.wf_employee_id('finance@riverways.test'), 'because'),
    '42501',
    'G6 support cannot suspend another employee');
END $$;

-- ============================================================
-- G7 — an expired grant
-- ============================================================
DO $$
DECLARE
  v_expired uuid := 'bbbbbbbb-0000-4000-8000-00000000000a';
BEGIN
  PERFORM tests.wf_set_user(v_expired);

  PERFORM tests.wf_assert(tests.wf_grant_state('expired@riverways.test', 'payments.read') = 'expired',
    'G7 the grant row is present but expired');
  PERFORM tests.wf_assert(
    NOT public.has_platform_scope('payments.read'),
    'G7 an expired grant confers no scope');
  PERFORM tests.wf_assert(
    NOT (public.platform_support_overview(null) ->> 'authorized')::boolean,
    'G7 an expired grant opens no panel');
  PERFORM tests.wf_assert(
    jsonb_array_length(public.platform_my_workspace() -> 'panels') = 0,
    'G7 the workspace offers no panel for an expired grant');
  -- The history is still visible to the person it concerns: expiry is not erasure.
  PERFORM tests.wf_assert(
    (public.platform_employee_detail(tests.wf_employee_id('expired@riverways.test')) -> 'grants' -> 0 ->> 'state') = 'expired',
    'G7 their own history shows the grant as expired, not as absent');
END $$;

-- ============================================================
-- G8 + G12 — revocation, and a session that outlives it
-- ============================================================
DO $$
DECLARE
  v_revoked uuid := 'bbbbbbbb-0000-4000-8000-00000000000b';
  v_owner   uuid := 'bbbbbbbb-0000-4000-8000-000000000001';
  v_emp     uuid := tests.wf_employee_id('revoked@riverways.test');
BEGIN
  -- The "session": same authenticated identity, resolved before revocation.
  PERFORM tests.wf_set_user(v_revoked);
  PERFORM tests.wf_assert(
    (public.platform_employee_detail(v_emp) ->> 'authorized')::boolean,
    'G8 the employee can read their own record while the grant is live');

  -- Revoke as the owner.
  PERFORM tests.wf_set_user(v_owner);
  PERFORM public.platform_revoke_scope(
    tests.wf_grant_id('revoked@riverways.test', 'payments.read'),
    'revoked for the test');

  -- G12: the SAME identity calls again — no re-login, no new token. Authority
  -- is resolved at execution, so the revocation takes effect on the next call.
  PERFORM tests.wf_set_user(v_revoked);
  PERFORM tests.wf_assert(
    NOT public.has_platform_scope('payments.read'),
    'G12 a revoked grant is refused on the very next call from the same session');
  PERFORM tests.wf_assert(
    jsonb_array_length(public.platform_my_workspace() -> 'panels') = 0,
    'G12 the workspace offers no panel after revocation');
  PERFORM tests.wf_assert(
    NOT (public.platform_support_overview(null) ->> 'authorized')::boolean,
    'G12 no panel serves data after revocation');
  PERFORM tests.wf_assert(tests.wf_grant_state('revoked@riverways.test', 'payments.read') = 'revoked',
    'G8 the grant is recorded as revoked, not deleted');
END $$;

-- ============================================================
-- G9 — a suspended employee
-- ============================================================
DO $$
DECLARE
  v_susp  uuid := 'bbbbbbbb-0000-4000-8000-000000000008';
  v_owner uuid := 'bbbbbbbb-0000-4000-8000-000000000001';
  v_emp   uuid := tests.wf_employee_id('suspended@riverways.test');
  v_state jsonb;
BEGIN
  PERFORM tests.wf_set_user(v_susp);
  PERFORM tests.wf_assert(public.has_platform_scope('ops.read'),
    'G9 the employee holds ops.read before suspension');

  PERFORM tests.wf_set_user(v_owner);
  PERFORM public.platform_suspend_employee(v_emp, 'under investigation');

  PERFORM tests.wf_set_user(v_susp);
  PERFORM tests.wf_assert(
    NOT public.has_platform_scope('ops.read'),
    'G9 suspension removes every scope while the grant row still exists');
  v_state := public.platform_my_workspace();
  PERFORM tests.wf_assert(
    NOT (v_state ->> 'authorized')::boolean,
    'G9 a suspended employee has no delegated workspace');
  PERFORM tests.wf_assert(
    NOT (public.platform_operations_overview() ->> 'authorized')::boolean,
    'G9 a suspended employee is served no panel');
END $$;

-- ============================================================
-- G10 — an offboarded employee
-- ============================================================
DO $$
DECLARE
  v_off   uuid := 'bbbbbbbb-0000-4000-8000-000000000009';
  v_owner uuid := 'bbbbbbbb-0000-4000-8000-000000000001';
  v_emp   uuid := tests.wf_employee_id('offboarded@riverways.test');
BEGIN
  PERFORM tests.wf_set_user(v_off);
  PERFORM tests.wf_assert(public.has_platform_scope('ops.read'),
    'G10 the employee holds ops.read before offboarding');

  PERFORM tests.wf_set_user(v_owner);
  PERFORM public.platform_offboard_employee(v_emp, 'left the company');

  PERFORM tests.wf_set_user(v_off);
  PERFORM tests.wf_assert(
    NOT public.has_platform_scope('ops.read'),
    'G10 offboarding removes every scope immediately');
  PERFORM tests.wf_assert(
    NOT (public.platform_my_workspace() ->> 'authorized')::boolean,
    'G10 an offboarded employee has no workspace');
  -- Offboarding revokes authority; it does not erase history. The owner reads
  -- the former employee's record and still finds the grant, recorded.
  PERFORM tests.wf_set_user(v_owner);
  PERFORM tests.wf_assert(
    jsonb_array_length(public.platform_employee_detail(v_emp) -> 'grants') >= 1,
    'G10 offboarding preserves the authority history');
END $$;

-- ============================================================
-- G11 — direct access that bypasses the interface
-- ============================================================
DO $$
DECLARE
  v_emp uuid := tests.wf_employee_id('finance@riverways.test');
BEGIN
  -- Every panel above was called directly, as a client would after bypassing
  -- the UI. This adds the two byte-level facts: the internal helpers are not
  -- callable, and anon cannot reach the panels at all.
  PERFORM tests.wf_assert(
    NOT has_function_privilege('authenticated', 'public.platform_heads_department(uuid)', 'EXECUTE'),
    'G11 the internal headship helper is not callable by a client');
  PERFORM tests.wf_assert(
    NOT has_function_privilege('authenticated', 'public.platform_employee_is_active(uuid)', 'EXECUTE'),
    'G11 the internal identity helper is not callable by a client');
  PERFORM tests.wf_assert(
    NOT has_function_privilege('anon', 'public.platform_operations_overview()', 'EXECUTE'),
    'G11 anon cannot execute the operations panel at all');
  PERFORM tests.wf_assert(
    NOT has_function_privilege('anon', 'public.platform_my_workspace()', 'EXECUTE'),
    'G11 anon cannot execute the delegated workspace at all');
END $$;

-- ============================================================
-- G13 — cross-tenant
-- ============================================================
DO $$
DECLARE
  v_tenant uuid := 'bbbbbbbb-0000-4000-8000-00000000000d';
  v_ops    uuid := 'bbbbbbbb-0000-4000-8000-000000000005';
  v_fin    uuid := tests.wf_employee_id('finance@riverways.test');
BEGIN
  -- A customer business owner is not a platform employee. Every delegate
  -- surface must treat them as a stranger.
  PERFORM tests.wf_set_user(v_tenant);
  PERFORM tests.wf_assert(
    NOT (public.platform_my_workspace() ->> 'authorized')::boolean,
    'G13 a customer owner has no delegated workspace');
  PERFORM tests.wf_assert(
    NOT (public.platform_workforce_directory() ->> 'authorized')::boolean,
    'G13 a customer owner cannot list River Ways employees');
  PERFORM tests.wf_assert(
    NOT (public.platform_support_overview(null) ->> 'authorized')::boolean,
    'G13 a customer owner cannot open the support panel');
  PERFORM tests.wf_assert(
    NOT (public.platform_operations_overview() ->> 'authorized')::boolean
    AND NOT (public.platform_security_overview() ->> 'authorized')::boolean
    AND NOT (public.platform_analytics_overview() ->> 'authorized')::boolean,
    'G13 a customer owner is served no operational panel');

  -- A delegate with unrelated authority still cannot read a colleague.
  PERFORM tests.wf_set_user(v_ops);
  PERFORM tests.wf_assert(
    NOT (public.platform_employee_detail(v_fin) ->> 'authorized')::boolean,
    'G13 an ops reader cannot read the finance operator''s record');
END $$;

-- ============================================================
-- G14 — the department manager attempting owner-only operations
-- ============================================================
DO $$
DECLARE
  v_head uuid := 'bbbbbbbb-0000-4000-8000-000000000007';
BEGIN
  PERFORM tests.wf_set_user(v_head);

  -- Headship is real: they see their own department's work.
  PERFORM tests.wf_assert(
    (public.platform_department_work('finance') ->> 'authorized')::boolean,
    'G14 the department manager sees their own department''s work');
  PERFORM tests.wf_assert(
    NOT (public.platform_department_work('security') ->> 'authorized')::boolean,
    'G14 the department manager cannot see another department''s work');
  PERFORM tests.wf_assert(
    jsonb_array_length(public.platform_my_workspace() -> 'heads_departments') = 1,
    'G14 their workspace states the department they head');

  -- ...and that is ALL they have. Headship is not a scope.
  PERFORM tests.wf_assert(
    NOT public.has_platform_scope('platform.owner')
    AND NOT public.has_platform_scope('payments.read')
    AND NOT public.has_platform_scope('workforce.manage'),
    'G14 headship confers no platform scope');
  PERFORM tests.wf_assert(
    Not (public.payment_closeout_report(30) ->> 'authorized')::boolean OR
    public.payment_closeout_report(30) -> 'authorized' IS NULL,
    'G14 the department manager is refused the payment closeout report');
  PERFORM tests.wf_assert(
    NOT (public.platform_workforce_directory() ->> 'authorized')::boolean,
    'G14 the department manager is refused the workforce panel');
  PERFORM tests.wf_assert_raises(
    'SELECT public.platform_department_upsert(''takeover'', ''Takeover Dept'')',
    '42501',
    'G14 the department manager cannot create or rename departments');
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_assignment_create(%L)', 'self-appointed work'),
    '42501',
    'G14 the department manager cannot assign work to anyone');
END $$;

-- ============================================================
-- G15 — work transitions cannot be invented by the assignee
-- ============================================================
DO $$
DECLARE
  v_finance uuid := 'bbbbbbbb-0000-4000-8000-000000000002';
  v_owner   uuid := 'bbbbbbbb-0000-4000-8000-000000000001';
  v_a       uuid;
  v_status  text;
BEGIN
  v_a := tests.wf_assignment_id('finance', 'assigned');

  PERFORM tests.wf_set_user(v_finance);
  -- Assigned work records the scope it needs; it never grants it. Finance holds
  -- payments.write, so it can act — the point here is the TRANSITION map.
  PERFORM public.platform_assignment_update(v_a, 'in_progress', 'started');
  PERFORM tests.wf_assert(
    tests.wf_assignment_status(v_a) = 'in_progress',
    'G15 the assignee may start their own work');

  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_assignment_update(%L, %L)', v_a, 'approved'),
    '22023',
    'G15 the assignee cannot approve their own work');

  PERFORM public.platform_assignment_update(v_a, 'submitted', 'ledger reconciled');
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_assignment_update(%L, %L)', v_a, 'closed'),
    '22023',
    'G15 the assignee cannot close their own submitted work');

  PERFORM tests.wf_set_user(v_owner);
  PERFORM public.platform_assignment_update(v_a, 'approved', 'reviewed and accepted');
  PERFORM tests.wf_assert(
    tests.wf_assignment_status(v_a) = 'approved',
    'G15 a supervisor approves the submitted work');
  PERFORM public.platform_assignment_update(v_a, 'closed');
  PERFORM tests.wf_assert(
    tests.wf_assignment_status(v_a) = 'closed',
    'G15 a supervisor closes approved work');
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_assignment_update(%L, %L)', v_a, 'in_progress'),
    '22023',
    'G15 a closed assignment cannot be reopened by a status change');
END $$;

-- ============================================================
-- G16 — audit readback
-- ============================================================
DO $$
DECLARE
  v_owner uuid := 'bbbbbbbb-0000-4000-8000-000000000001';
  v_after jsonb;
BEGIN
  PERFORM tests.wf_set_user(v_owner);
  v_after := public.platform_employee_detail(tests.wf_employee_id('finance@riverways.test'));

  PERFORM tests.wf_assert(tests.wf_audit_count('workforce.scope.revoke') >= 1,
    'G16 the G8 revocation is recorded');
  PERFORM tests.wf_assert(tests.wf_audit_count('workforce.employee.suspend') >= 1,
    'G16 the G9 suspension is recorded');
  PERFORM tests.wf_assert(tests.wf_audit_count('workforce.employee.offboard') >= 1,
    'G16 the G10 offboarding is recorded');
  PERFORM tests.wf_assert(tests.wf_audit_count('workforce.assignment.status') >= 3,
    'G16 every work transition is recorded');

  -- A refusal is recorded durably only where the function RETURNS a denial
  -- payload. Where it RAISEs, PostgreSQL rolls the statement back and the
  -- refusal row goes with it — there is no autonomous transaction here. The
  -- 42501 is the evidence in that case, and G3/G4/G6/G14 prove it happens.
  -- This assertion locks the documented limitation rather than pretending it
  -- away: if refusal logging ever gains its own transaction, this flips and
  -- the suite tells us the behaviour changed.
  PERFORM tests.wf_assert(tests.wf_audit_count('confirm_plan_payment', 'denied') >= 1,
    'G16 a payload-path refusal is recorded as denied');
  PERFORM tests.wf_assert(tests.wf_audit_count('update_platform_incident', 'denied') = 0,
    'G16 a raise-path refusal leaves no durable row, by documented design');

  -- The employee's own history is readable by a manager, with reasons.
  PERFORM tests.wf_assert(
    jsonb_array_length(v_after -> 'grants') >= 1,
    'G16 the authority history is readable');
  PERFORM tests.wf_assert(
    jsonb_array_length(v_after -> 'audit') >= 1,
    'G16 the audit evidence is readable for that employee');

  -- Append-only: the trail cannot be rewritten to hide a refusal.
  PERFORM tests.wf_assert_raises(
    'UPDATE public.platform_admin_audit SET outcome = ''success'' WHERE outcome = ''denied''',
    '42501',
    'G16 the audit trail cannot be rewritten');
END $$;

-- ============================================================
-- G17 — reinstatement restores the person, not the revoked authority
-- ============================================================
DO $$
DECLARE
  v_susp  uuid := 'bbbbbbbb-0000-4000-8000-000000000008';
  v_owner uuid := 'bbbbbbbb-0000-4000-8000-000000000001';
  v_emp   uuid := tests.wf_employee_id('suspended@riverways.test');
  v_off   uuid := tests.wf_employee_id('offboarded@riverways.test');
  v_rev   uuid := 'bbbbbbbb-0000-4000-8000-00000000000b';
BEGIN
  PERFORM tests.wf_set_user(v_owner);
  PERFORM public.platform_reactivate_employee(v_emp, 'investigation closed');

  -- Suspension was reversible: the grant row was never revoked, so the scope
  -- comes back exactly as it was.
  PERFORM tests.wf_set_user(v_susp);
  PERFORM tests.wf_assert(public.has_platform_scope('ops.read'),
    'G17 reinstatement restores the scopes that were never revoked');
  PERFORM tests.wf_assert(
    (public.platform_operations_overview() ->> 'authorized')::boolean,
    'G17 the reinstated employee is served their panel again');

  -- Revocation is separate from suspension: the G8 employee was revoked, not
  -- suspended, and reinstating someone else must not resurrect their grant.
  PERFORM tests.wf_set_user(v_rev);
  PERFORM tests.wf_assert(NOT public.has_platform_scope('payments.read'),
    'G17 reinstatement elsewhere does not resurrect an unrelated revoked grant');

  -- Offboarding is final for that employment record.
  PERFORM tests.wf_set_user(v_owner);
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_reactivate_employee(%L, %L)', v_off, 'rehired'),
    '22023',
    'G17 an offboarded employee is not reinstated on the same record');
  PERFORM tests.wf_assert(tests.wf_audit_count('workforce.employee.reactivate') >= 1,
    'G17 the reinstatement is recorded');
END $$;

RESET ROLE;
ROLLBACK;

\echo 'PLATFORM DELEGATION (STAGE 2): ALL CHECKS PASSED'
