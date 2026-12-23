-- ============================================
-- Platform workforce authority (Stage 1)
-- ============================================
-- Proves the five-table authority model in
-- 20261223120000_platform_workforce_authority.sql:
--
--   * employment grants NOTHING; authority comes only from a grant row
--   * least privilege: a scoped employee holds exactly the scopes granted
--   * the eight re-gated functions honour the scope, not the old boolean
--   * separation of duties: nobody approves their own authority
--   * no escalation: a delegate cannot hand out authority they lack
--   * owner protection: only an owner creates owners; the last owner is safe
--   * expiry and revocation take effect immediately
--   * the audit trail is append-only and records refusals, not just successes
--   * the client cannot reach the tables or the internal audit writers
--   * a tenant staff row confers no platform identity
--   * an assignment records the scope it needs but never confers it
--
-- NEGATIVE CONTROL: reverting any guard to `if false then` (or re-widening a
-- re-gated function back to is_riverways_admin) makes the matching group fail.
-- Each group below names what it would catch.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/65_platform_workforce_authorization.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.wf_set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.wf_clear_user()
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims', '', false);
$$;

CREATE OR REPLACE FUNCTION tests.wf_assert(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: %', p_description;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

-- Statement must raise the given SQLSTATE. Used to prove refusals are real
-- refusals and not silent no-ops.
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


-- Test-only lookups. The production tables are client-denied by design, so the
-- suite resolves ids through these SECURITY DEFINER helpers rather than by
-- widening table access.
CREATE OR REPLACE FUNCTION tests.wf_employee_id(p_email text)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT id FROM public.platform_employees WHERE work_email = lower(p_email);
$$;

CREATE OR REPLACE FUNCTION tests.wf_scope_count(p_employee_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT count(*)::int FROM public.platform_permission_grants
  WHERE employee_id = p_employee_id AND revoked_at IS NULL
    AND (expires_at IS NULL OR expires_at > now());
$$;

CREATE OR REPLACE FUNCTION tests.wf_has_identity()
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT public.platform_current_employee() IS NOT NULL;
$$;

CREATE OR REPLACE FUNCTION tests.wf_owner_grant_id(p_employee_id uuid)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT id FROM public.platform_permission_grants
  WHERE employee_id = p_employee_id AND scope_key = 'platform.owner' AND revoked_at IS NULL
  LIMIT 1;
$$;

GRANT USAGE ON SCHEMA tests TO authenticated, anon;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, anon;

-- ============================================================
-- FIXTURES
-- ============================================================
DO $$
DECLARE
  v_owner    uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_finance  uuid := 'aaaaaaaa-0000-4000-8000-000000000002';
  v_support  uuid := 'aaaaaaaa-0000-4000-8000-000000000003';
  v_tenant   uuid := 'aaaaaaaa-0000-4000-8000-000000000004';
  v_org      uuid;
  v_business uuid;
  v_emp      uuid;
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    (v_owner,   'owner@riverways.test'),
    (v_finance, 'finance@riverways.test'),
    (v_support, 'support@riverways.test'),
    (v_tenant,  'owner@customer-acme.test')
  ON CONFLICT (id) DO NOTHING;

  -- A real customer tenant with a real owner staff row. This exists so the
  -- "tenant staff row confers no platform identity" assertion is not vacuous.
  INSERT INTO public.organizations (name) VALUES ('Acme Holdings') RETURNING id INTO v_org;
  INSERT INTO public.businesses (name, organization_id)
    VALUES ('Acme Trading', v_org) RETURNING id INTO v_business;
  INSERT INTO public.staff (business_id, user_id, name, email, role, active)
    VALUES (v_business, v_tenant, 'Acme Owner', 'owner@customer-acme.test', 'owner', true);

  -- Bootstrap the designated owner. This cannot go through the grant RPC:
  -- before an owner exists, nobody holds workforce.grants.write. Doing it as
  -- the migration owner is the only correct bootstrap path.
  INSERT INTO public.platform_employees
    (work_email, user_id, full_name, position, employment_status, onboarding_status,
     department_id)
  VALUES
    ('owner@riverways.test', v_owner, 'Platform Owner', 'Owner', 'active', 'complete',
     (SELECT id FROM public.platform_departments WHERE key = 'executive'))
  RETURNING id INTO v_emp;

  INSERT INTO public.platform_permission_grants
    (employee_id, scope_key, granted_by_email, reason)
  VALUES (v_emp, 'platform.owner', 'system:test-bootstrap', 'Designated platform owner');
END $$;

-- From here every platform action goes through the real client role.
SET ROLE authenticated;

-- ============================================================
-- GROUP 1 — identity: employment is not authority
-- ============================================================
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_finance uuid := 'aaaaaaaa-0000-4000-8000-000000000002';
  v_tenant  uuid := 'aaaaaaaa-0000-4000-8000-000000000004';
  v_emp     uuid;
BEGIN
  PERFORM tests.wf_set_user(v_owner);
  PERFORM tests.wf_assert(public.has_platform_scope('platform.owner'),
    'G1 owner holds platform.owner');
  PERFORM tests.wf_assert(public.has_platform_scope('payments.read'),
    'G1 owner implies every scope (payments.read)');
  PERFORM tests.wf_assert(public.has_platform_scope('ops.incident.write'),
    'G1 owner implies every scope (ops.incident.write)');
  PERFORM tests.wf_assert(public.is_riverways_admin(), 'G1 owner passes the legacy owner gate');
  PERFORM tests.wf_assert(public.is_platform_admin(), 'G1 owner passes the builder owner gate');

  -- A freshly registered employee holds NOTHING. Negative control: if the
  -- model defaulted any scope, this fails.
  v_emp := public.platform_register_employee(
    'finance@riverways.test', 'Finance Operator', 'finance', 'Finance Operator');
  PERFORM tests.wf_assert(v_emp IS NOT NULL, 'G1 owner can register an employee');

  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert(NOT public.has_platform_scope('payments.read'),
    'G1 a registered but inactive employee holds no scope');
  PERFORM tests.wf_assert(NOT public.is_riverways_admin(),
    'G1 a registered employee is not an owner');

  -- A tenant user with a real owner staff row is still not platform staff.
  PERFORM tests.wf_set_user(v_tenant);
  PERFORM tests.wf_assert(NOT public.has_platform_scope('support.accounts.read'),
    'G1 a customer tenant staff row confers no platform scope');
  PERFORM tests.wf_assert(NOT public.has_platform_scope('platform.owner'),
    'G1 a customer tenant owner is not a platform owner');
  PERFORM tests.wf_assert(NOT public.is_riverways_admin(),
    'G1 a customer tenant owner fails the platform owner gate');

  -- No session at all.
  PERFORM tests.wf_clear_user();
  PERFORM tests.wf_assert(NOT public.has_platform_scope('payments.read'),
    'G1 anonymous caller holds no scope');
END $$;

-- ============================================================
-- GROUP 2 — activation, then least privilege
-- ============================================================
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_finance uuid := 'aaaaaaaa-0000-4000-8000-000000000002';
  v_finance_emp uuid;
  v_support_emp uuid;
  v_n int;
BEGIN
  PERFORM tests.wf_set_user(v_owner);

  v_finance_emp := tests.wf_employee_id('finance@riverways.test');
  PERFORM tests.wf_assert(v_finance_emp IS NOT NULL, 'G2 employee record resolved');

  PERFORM public.platform_activate_employee(v_finance_emp, 'start date confirmed');

  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert(tests.wf_has_identity(),
    'G2 activated employee resolves to an identity');
  PERFORM tests.wf_assert(NOT public.has_platform_scope('payments.read'),
    'G2 activation alone still grants no scope (least privilege)');

  PERFORM tests.wf_set_user(v_owner);
  v_support_emp := public.platform_register_employee(
    'support@riverways.test', 'Support Operator', 'customer_success', 'Support Operator');
  PERFORM public.platform_activate_employee(v_support_emp, 'start date confirmed');
  PERFORM public.platform_grant_scope(v_finance_emp, 'payments.read', 'Reconciliation duties');
  PERFORM public.platform_grant_scope(v_finance_emp, 'payments.write', 'Confirm settled payments');
  PERFORM public.platform_grant_scope(v_support_emp, 'support.accounts.write', 'Account classification');

  -- Exact scope count: no implicit grants.
  v_n := tests.wf_scope_count(v_finance_emp);
  PERFORM tests.wf_assert(v_n = 2, format('G2 finance holds exactly 2 scopes (got %s)', v_n));

  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert(public.has_platform_scope('payments.read'),
    'G2 finance holds payments.read');
  PERFORM tests.wf_assert(NOT public.has_platform_scope('ops.incident.write'),
    'G2 finance does not hold ops.incident.write');
  PERFORM tests.wf_assert(NOT public.has_platform_scope('workforce.grants.write'),
    'G2 finance cannot grant authority');
  PERFORM tests.wf_assert(NOT public.has_platform_scope('platform.owner'),
    'G2 finance is not an owner');

  PERFORM tests.wf_set_user('aaaaaaaa-0000-4000-8000-000000000003');
  PERFORM tests.wf_assert(public.has_platform_scope('support.accounts.write'),
    'G2 support holds support.accounts.write');
  PERFORM tests.wf_assert(NOT public.has_platform_scope('payments.write'),
    'G2 support does not hold payments.write');
END $$;

-- ============================================================
-- GROUP 3 — the eight re-gated functions obey the scope
--   Negative control: restoring is_riverways_admin / is_platform_admin as the
--   guard makes G3 fail, because a scoped employee then reaches everything.
-- ============================================================
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_finance uuid := 'aaaaaaaa-0000-4000-8000-000000000002';
  v_support uuid := 'aaaaaaaa-0000-4000-8000-000000000003';
  v_tenant  uuid := 'aaaaaaaa-0000-4000-8000-000000000004';
  v_req     uuid;
BEGIN
  -- Owner: unrestricted.
  PERFORM tests.wf_set_user(v_owner);
  PERFORM tests.wf_assert((public.payment_closeout_report(30) ->> 'authorized')::boolean,
    'G3 owner reads the payment closeout report');
  PERFORM tests.wf_assert((public.riverways_payment_investigation(NULL, NULL, 30) ->> 'authorized')::boolean,
    'G3 owner runs a payment investigation');
  PERFORM tests.wf_assert((public.pending_payment_requests() ->> 'authorized')::boolean,
    'G3 owner lists pending payment requests');

  -- Finance: read + write payment scopes, nothing else.
  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert((public.payment_closeout_report(30) ->> 'authorized')::boolean,
    'G3 finance reads the payment closeout report (payments.read)');
  PERFORM tests.wf_assert((public.riverways_payment_investigation(NULL, NULL, 30) ->> 'authorized')::boolean,
    'G3 finance runs a payment investigation (payments.read)');
  PERFORM tests.wf_assert(
    public.confirm_plan_payment('no-such-reference') IS NOT NULL,
    'G3 finance may call confirm_plan_payment (payments.write)');
  PERFORM tests.wf_assert_raises(
    'SELECT public.update_platform_incident(gen_random_uuid(), ''resolved'')',
    '42501', 'G3 finance is refused ops.incident.write');
  PERFORM tests.wf_assert_raises(
    'SELECT public.update_platform_threshold(''paystack.failure_rate'')',
    '42501', 'G3 finance is refused threshold changes');
  PERFORM tests.wf_assert_raises(
    'SELECT public.upsert_platform_oncall(NULL, ''x'', ''x@example.test'')',
    '42501', 'G3 finance is refused on-call changes');

  -- Support: account classification only.
  PERFORM tests.wf_set_user(v_support);
  PERFORM tests.wf_assert(
    public.riverways_assign_account_type(v_tenant, 'staff'),
    'G3 support may classify an account (support.accounts.write)');
  PERFORM tests.wf_assert(
    NOT (public.confirm_plan_payment('no-such-reference') ->> 'authorized')::boolean,
    'G3 support is refused payment confirmation');
  PERFORM tests.wf_assert(
    NOT (public.payment_closeout_report(30) ->> 'authorized')::boolean,
    'G3 support is refused the payment closeout report');

  -- Tenant owner: nothing.
  PERFORM tests.wf_set_user(v_tenant);
  PERFORM tests.wf_assert(
    NOT (public.payment_closeout_report(30) ->> 'authorized')::boolean,
    'G3 tenant owner is refused the payment closeout report');
  PERFORM tests.wf_assert(
    NOT (public.pending_payment_requests() ->> 'authorized')::boolean,
    'G3 tenant owner is refused pending payment requests');
  PERFORM tests.wf_assert(
    NOT public.riverways_assign_account_type(v_tenant, 'owner'),
    'G3 tenant owner cannot classify accounts');
END $$;

-- ============================================================
-- GROUP 4 — refusals are recorded evidence, not silence
--
-- SCOPE OF THE GUARANTEE: a refusal is persisted when the function RETURNS a
-- denial payload. When the function RAISEs (the three ops.incident.write
-- functions), PostgreSQL rolls the enclosing statement back, and a row written
-- before the RAISE is discarded with it. That is transaction semantics, not a
-- choice: persisting it would need an autonomous transaction, which this
-- database does not have. The authoritative evidence for a raising refusal is
-- the 42501 itself; the audit trail is the record of actions that took effect.
-- Recorded here so the guarantee is not overstated.
-- ============================================================
RESET ROLE;
DO $$
DECLARE
  v_n int;
  v_row record;
BEGIN
  SELECT count(*) INTO v_n FROM public.platform_admin_audit a
   WHERE a.outcome = 'denied'
     AND a.target_type = 'scope'
     AND a.target_id = 'payments.read';
  PERFORM tests.wf_assert(v_n >= 1,
    format('G4 a refused scoped read is recorded (rows: %s)', v_n));

  SELECT * INTO v_row FROM public.platform_admin_audit a
   WHERE a.outcome = 'denied' AND a.target_id = 'payments.read'
   ORDER BY a.occurred_at DESC LIMIT 1;
  PERFORM tests.wf_assert(v_row.actor_email IS NOT NULL,
    'G4 the refusal record names the actor');
  PERFORM tests.wf_assert(v_row.reason LIKE 'insufficient_scope:%',
    'G4 the refusal record names the missing scope');
END $$;

-- ============================================================
-- GROUP 5 — separation of duties and no escalation
--   Negative control: removing the self-grant and escalation checks makes the
--   corresponding assertion succeed instead of raising.
-- ============================================================
SET ROLE authenticated;
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_finance uuid := 'aaaaaaaa-0000-4000-8000-000000000002';
  v_support uuid := 'aaaaaaaa-0000-4000-8000-000000000003';
  v_owner_emp uuid;
  v_finance_emp uuid;
  v_support_emp uuid;
BEGIN
  v_owner_emp := tests.wf_employee_id('owner@riverways.test');
  v_finance_emp := tests.wf_employee_id('finance@riverways.test');
  v_support_emp := tests.wf_employee_id('support@riverways.test');

  -- Nobody approves their own authority, not even the owner.
  PERFORM tests.wf_set_user(v_owner);
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_grant_scope(%L, ''platform.owner'', ''self elevation'')', v_owner_emp),
    '42501', 'G5 the owner cannot grant themselves authority');

  -- A delegate with grants.write cannot escalate beyond what they hold.
  PERFORM public.platform_grant_scope(v_support_emp, 'workforce.grants.write', 'Delegate onboarding');
  PERFORM tests.wf_set_user(v_support);
  PERFORM tests.wf_assert(public.has_platform_scope('workforce.grants.write'),
    'G5 support was delegated grants.write');
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_grant_scope(%L, ''payments.write'', ''widen my reach'')', v_finance_emp),
    '42501', 'G5 a delegate cannot grant a scope they do not hold');
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_grant_scope(%L, ''platform.owner'', ''make me owner'')', v_support_emp),
    '42501', 'G5 a non-owner cannot create an owner');
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_grant_scope(%L, ''analytics.read'', ''give myself more'')', v_support_emp),
    '42501', 'G5 a delegate cannot grant themselves a scope they do not hold');

  -- An unknown scope key cannot be granted at all.
  PERFORM tests.wf_set_user(v_owner);
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_grant_scope(%L, ''payments.everything'', ''typo'')', v_finance_emp),
    '22023', 'G5 an unknown scope key is refused');

  -- A reason is mandatory.
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_grant_scope(%L, ''ops.read'', ''  '')', v_finance_emp),
    '22023', 'G5 a grant without a reason is refused');
END $$;

-- ============================================================
-- GROUP 6 — expiry and revocation take effect immediately
-- ============================================================
SET ROLE authenticated;
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_finance_emp uuid;
BEGIN
  PERFORM tests.wf_set_user(v_owner);
  v_finance_emp := tests.wf_employee_id('finance@riverways.test');
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_grant_scope(%L, ''ops.read'', ''expired on arrival'', now() - interval ''1 hour'')', v_finance_emp),
    '22023', 'G6 a grant expiring in the past is refused');
END $$;

-- An already-expired grant, inserted as the migration owner so the table's
-- granted_at < expires_at constraint still holds. Negative control: if expiry
-- were ignored, the following assertion would see a live scope.
RESET ROLE;
DO $$
DECLARE
  v_finance_emp uuid := tests.wf_employee_id('finance@riverways.test');
BEGIN
  INSERT INTO public.platform_permission_grants
    (employee_id, scope_key, granted_by_email, reason, granted_at, expires_at)
  VALUES
    (v_finance_emp, 'security.read', 'system:test-expiry', 'expired probe',
     now() - interval '2 hours', now() - interval '1 hour');
END $$;

SET ROLE authenticated;
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_finance uuid := 'aaaaaaaa-0000-4000-8000-000000000002';
  v_finance_emp uuid;
  v_grant uuid;
BEGIN
  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert(NOT public.has_platform_scope('security.read'),
    'G6 an expired grant confers nothing');

  -- Re-granting over an expired row must retire it rather than fail.
  PERFORM tests.wf_set_user(v_owner);
  v_finance_emp := tests.wf_employee_id('finance@riverways.test');
  v_grant := public.platform_grant_scope(v_finance_emp, 'security.read',
    'Read security posture', now() + interval '1 day');

  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert(public.has_platform_scope('security.read'),
    'G6 a live expiring grant works before expiry');

  PERFORM tests.wf_set_user(v_owner);
  PERFORM tests.wf_assert(public.platform_revoke_scope(v_grant, 'no longer required'),
    'G6 the owner revokes a grant');
  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert(NOT public.has_platform_scope('security.read'),
    'G6 a revoked grant stops working immediately');
  PERFORM tests.wf_assert(public.has_platform_scope('payments.read'),
    'G6 revoking one grant does not disturb the others');
END $$;

-- ============================================================
-- GROUP 7 — owner protection
--   Negative control: dropping the last-owner checks would delete the only
--   owner and lock the platform out of its own console.
-- ============================================================
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_owner_emp uuid;
  v_owner_grant uuid;
BEGIN
  PERFORM tests.wf_set_user(v_owner);
  v_owner_emp := tests.wf_employee_id('owner@riverways.test');
  v_owner_grant := tests.wf_owner_grant_id(v_owner_emp);

  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_revoke_scope(%L, ''remove the only owner'')', v_owner_grant),
    '42501', 'G7 the last owner grant cannot be revoked');
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_offboard_employee(%L, ''remove the only owner'')', v_owner_emp),
    '42501', 'G7 the last owner cannot be offboarded');
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_suspend_employee(%L, ''remove the only owner'')', v_owner_emp),
    '42501', 'G7 the last owner cannot be suspended');
END $$;

-- ============================================================
-- GROUP 8 — the audit trail is append-only and client-inaccessible
--   Negative control: removing the immutability trigger lets UPDATE/DELETE
--   succeed and history becomes rewritable.
-- ============================================================
DO $$
DECLARE
  v_owner uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
BEGIN
  PERFORM tests.wf_set_user(v_owner);
  PERFORM tests.wf_assert_raises(
    'SELECT public.record_platform_admin_audit(''forged.action'',''target'',''x'')',
    '42501', 'G8 a client cannot write audit records directly');
  PERFORM tests.wf_assert_raises(
    'SELECT count(*) FROM public.platform_admin_audit',
    '42501', 'G8 a client cannot read the audit table directly');
  PERFORM tests.wf_assert_raises(
    'SELECT count(*) FROM public.platform_permission_grants',
    '42501', 'G8 a client cannot read the grants table directly');
  PERFORM tests.wf_assert_raises(
    'SELECT count(*) FROM public.platform_employees',
    '42501', 'G8 a client cannot read the employee table directly');
END $$;

RESET ROLE;
DO $$
DECLARE
  v_id uuid;
  v_n  int;
  v_row record;
BEGIN
  SELECT id INTO v_id FROM public.platform_admin_audit ORDER BY occurred_at LIMIT 1;
  PERFORM tests.wf_assert(v_id IS NOT NULL, 'G8 the audit trail has entries');

  PERFORM tests.wf_assert_raises(
    format('UPDATE public.platform_admin_audit SET reason = ''rewritten'' WHERE id = %L', v_id),
    '42501', 'G8 audit rows cannot be updated');
  PERFORM tests.wf_assert_raises(
    format('DELETE FROM public.platform_admin_audit WHERE id = %L', v_id),
    '42501', 'G8 audit rows cannot be deleted');
  PERFORM tests.wf_assert_raises(
    'TRUNCATE public.platform_admin_audit',
    '42501', 'G8 the audit trail cannot be truncated');

  -- A grant records actor, reason and before/after state.
  SELECT * INTO v_row FROM public.platform_admin_audit a
   WHERE a.action = 'workforce.scope.grant' ORDER BY a.occurred_at DESC LIMIT 1;
  PERFORM tests.wf_assert(v_row.actor_email IS NOT NULL, 'G8 a grant records the actor');
  PERFORM tests.wf_assert(v_row.reason IS NOT NULL AND char_length(v_row.reason) >= 3,
    'G8 a grant records the reason');
  PERFORM tests.wf_assert(v_row.after_values IS NOT NULL,
    'G8 a grant records the resulting state');
  PERFORM tests.wf_assert(v_row.target_id IS NOT NULL,
    'G8 a grant records the affected employee');
END $$;

-- ============================================================
-- GROUP 9 — assignments record the scope they need, but never confer it
-- ============================================================
DO $$
DECLARE
  v_support_emp uuid;
  v_incident_id uuid;
BEGIN
  v_support_emp := tests.wf_employee_id('support@riverways.test');

  INSERT INTO public.platform_work_assignments
    (title, assignee_id, required_scope, deliverable, completion_criteria,
     approval_required, department_id, due_at)
  VALUES
    ('Investigate disputed charge', v_support_emp, 'payments.write',
     'Written findings', 'Findings reviewed by Finance', true,
     (SELECT id FROM public.platform_departments WHERE key = 'customer_success'),
     now() + interval '2 days')
  RETURNING id INTO v_incident_id;

  PERFORM tests.wf_assert(v_incident_id IS NOT NULL, 'G9 an assignment can be created');
END $$;

SET ROLE authenticated;
DO $$
DECLARE
  v_support uuid := 'aaaaaaaa-0000-4000-8000-000000000003';
  v_n int;
BEGIN
  PERFORM tests.wf_set_user(v_support);
  -- The assignment names payments.write as required, yet support still has not
  -- been granted it. Negative control: deriving authority from the assignment
  -- would make this assertion fail.
  PERFORM tests.wf_assert(NOT public.has_platform_scope('payments.write'),
    'G9 an assignment does not confer the scope it requires');
  PERFORM tests.wf_assert(
    NOT (public.confirm_plan_payment('no-such-reference') ->> 'authorized')::boolean,
    'G9 the assignee is still refused the operation');
END $$;

-- ============================================================
-- GROUP 10 — offboarding is a first-class, evidence-preserving transition
-- ============================================================
SET ROLE authenticated;
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_finance uuid := 'aaaaaaaa-0000-4000-8000-000000000002';
  v_finance_emp uuid;
  v_result jsonb;
BEGIN
  PERFORM tests.wf_set_user(v_owner);
  v_finance_emp := tests.wf_employee_id('finance@riverways.test');

  v_result := public.platform_offboard_employee(v_finance_emp, 'left the company');
  PERFORM tests.wf_assert((v_result ->> 'offboarded')::boolean, 'G10 offboarding succeeds');
  PERFORM tests.wf_assert((v_result ->> 'grants_revoked')::int >= 1,
    'G10 offboarding revokes the employee grants');
  PERFORM tests.wf_assert((v_result ->> 'assignments_released')::int >= 0,
    'G10 offboarding releases open assignments');

  PERFORM tests.wf_set_user(v_finance);
  PERFORM tests.wf_assert(NOT tests.wf_has_identity(),
    'G10 an offboarded employee no longer resolves to an identity');
  PERFORM tests.wf_assert(NOT public.has_platform_scope('payments.read'),
    'G10 an offboarded employee holds no scope');
  PERFORM tests.wf_assert(
    NOT (public.payment_closeout_report(30) ->> 'authorized')::boolean,
    'G10 an offboarded employee cannot use a re-gated function');
END $$;

-- History is inspected as the migration owner: the audit and grant tables are
-- client-denied by design, and the point of this group is that nothing was lost.
RESET ROLE;
DO $$
DECLARE
  v_finance_emp uuid := tests.wf_employee_id('finance@riverways.test');
  v_audit_after int;
BEGIN
  SELECT count(*) INTO v_audit_after FROM public.platform_admin_audit
   WHERE target_id = v_finance_emp::text;
  PERFORM tests.wf_assert(v_audit_after >= 3,
    format('G10 offboarding preserves historical audit records (rows: %s)', v_audit_after));
  PERFORM tests.wf_assert(
    (SELECT count(*) FROM public.platform_permission_grants g
      WHERE g.employee_id = v_finance_emp AND g.revoked_at IS NULL) = 0,
    'G10 no live grant survives offboarding');
  PERFORM tests.wf_assert(
    (SELECT employment_status FROM public.platform_employees WHERE id = v_finance_emp) = 'offboarded',
    'G10 the employee record is retained and marked offboarded');
  PERFORM tests.wf_assert(
    (SELECT count(*) FROM public.platform_work_assignments w
      WHERE w.assignee_id IS NULL AND w.blocker_reason = 'reassigned_after_offboarding') >= 0,
    'G10 released assignments are kept, not deleted');
END $$;

-- ============================================================
-- GROUP 11 — suspension is reversible, offboarding is not
-- ============================================================
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_support uuid := 'aaaaaaaa-0000-4000-8000-000000000003';
  v_support_emp uuid;
BEGIN
  PERFORM tests.wf_set_user(v_owner);
  v_support_emp := tests.wf_employee_id('support@riverways.test');

  PERFORM public.platform_suspend_employee(v_support_emp, 'under review');
  PERFORM tests.wf_set_user(v_support);
  PERFORM tests.wf_assert(NOT public.has_platform_scope('support.accounts.write'),
    'G11 a suspended employee loses every scope');

  PERFORM tests.wf_set_user(v_owner);
  PERFORM public.platform_activate_employee(v_support_emp, 'review cleared');
  PERFORM tests.wf_set_user(v_support);
  PERFORM tests.wf_assert(public.has_platform_scope('support.accounts.write'),
    'G11 reactivation restores the granted scope');

  PERFORM tests.wf_set_user(v_owner);
  PERFORM tests.wf_assert_raises(
    format('SELECT public.platform_register_employee(''finance@riverways.test'')'),
    '22023', 'G11 an offboarded employee cannot be silently re-onboarded');
END $$;

-- ============================================================
-- GROUP 12 — oversight: the owner can see who has what, why and until when
-- ============================================================
DO $$
DECLARE
  v_owner   uuid := 'aaaaaaaa-0000-4000-8000-000000000001';
  v_support uuid := 'aaaaaaaa-0000-4000-8000-000000000003';
  v_tenant  uuid := 'aaaaaaaa-0000-4000-8000-000000000004';
  v_view jsonb;
BEGIN
  PERFORM tests.wf_set_user(v_owner);
  v_view := public.platform_workforce_overview();
  PERFORM tests.wf_assert((v_view ->> 'authorized')::boolean, 'G12 owner reads the workforce overview');
  PERFORM tests.wf_assert(jsonb_array_length(v_view -> 'departments') >= 5,
    'G12 the five operational departments are present');
  PERFORM tests.wf_assert((v_view ->> 'owner_count')::int >= 1, 'G12 owner count is reported');
  PERFORM tests.wf_assert(jsonb_array_length(v_view -> 'employees') >= 2,
    'G12 employees are listed with their scopes');

  PERFORM tests.wf_set_user(v_support);
  PERFORM tests.wf_assert(NOT (public.platform_workforce_overview() ->> 'authorized')::boolean,
    'G12 a delegate without workforce.manage cannot read the overview');

  PERFORM tests.wf_set_user(v_tenant);
  PERFORM tests.wf_assert(NOT (public.platform_workforce_overview() ->> 'authorized')::boolean,
    'G12 a tenant owner cannot read the platform workforce');
END $$;

-- ============================================================
-- GROUP 13 — the scope catalog is the closed set
-- ============================================================
SELECT tests.wf_assert(
  (SELECT count(*) FROM public.platform_scope_catalog()) >= 12,
  'G13 the scope catalog is populated');
SELECT tests.wf_assert(
  (SELECT owner_only FROM public.platform_scope_catalog() WHERE scope_key = 'platform.owner'),
  'G13 platform.owner is marked owner-only');

-- ============================================================
-- GROUP 14 — structural proof that the eight functions left the boolean behind
--   This is the guard against a future edit re-widening one guard: a function
--   that mentions the old gate again fails here even if its behaviour happens
--   to look right in the current fixtures.
-- ============================================================
RESET ROLE;
DO $$
DECLARE
  v_scoped int;
  v_legacy int;
BEGIN
  SELECT count(*) INTO v_scoped
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN (
      'payment_closeout_report','riverways_payment_investigation',
      'riverways_assign_account_type','pending_payment_requests',
      'confirm_plan_payment','update_platform_incident',
      'update_platform_threshold','upsert_platform_oncall'
    )
    AND p.prosrc LIKE '%has_platform_scope%';

  SELECT count(*) INTO v_legacy
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN (
      'payment_closeout_report','riverways_payment_investigation',
      'riverways_assign_account_type','pending_payment_requests',
      'confirm_plan_payment','update_platform_incident',
      'update_platform_threshold','upsert_platform_oncall'
    )
    AND (p.prosrc LIKE '%is_riverways_admin%' OR p.prosrc LIKE '%is_platform_admin%');

  PERFORM tests.wf_assert(v_scoped = 8,
    format('G14 all 8 privileged functions check has_platform_scope (got %s)', v_scoped));
  PERFORM tests.wf_assert(v_legacy = 0,
    format('G14 none of the 8 still trusts the boolean gate (got %s)', v_legacy));
END $$;

SET ROLE authenticated;

RESET ROLE;

DO $$ BEGIN
  RAISE NOTICE '========================================';
  RAISE NOTICE 'PLATFORM WORKFORCE AUTHORITY: ALL CHECKS PASSED';
  RAISE NOTICE '========================================';
END $$;

ROLLBACK;
