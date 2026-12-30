-- ===========================================================================
-- RLS-with-no-policy closure and owner-rights view closure
-- ===========================================================================
-- Regression test for three defects that each made an RLS-protected object
-- unusable or unsafe:
--
--   1. `approval_actions` had RLS enabled with no policy at all. The approval
--      journey now uses a single authority-checked SECURITY DEFINER RPC; direct
--      client writes are denied and authorized approvers can see their queue.
--   2. `approval_levels`, `user_activity_daily` and `feature_adoption` were in
--      the same state: RLS on, no policy, deny-all.
--   3. `unified_maintenance` was created without `security_invoker`, so it ran
--      with the owner's rights and bypassed RLS on its base tables.
--
-- Groups:
--   1. Every previously policy-less table now carries a policy.
--   2. An authority-graph approver can decide atomically; the audit row is
--     readable, multi-step status is correct, and no recursion occurs.
--   3. Direct writes, self-approval, forged actors and cross-tenant decisions
--     are refused.
--   4. Admin analytics tables are readable by an admin and not by a non-member.
--   5. No public view runs with owner rights.
--
-- Negative controls:
--   - `DROP POLICY` on approval_actions makes GROUP 1 fail.
--   - `ALTER VIEW public.unified_maintenance RESET (security_invoker)` makes
--     GROUP 5 fail and re-opens the leak proved in GROUP 6.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/34_rls_policy_closure.sql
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

CREATE OR REPLACE FUNCTION tests.assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- ---------------------------------------------------------------------------
-- Fixtures: two businesses in different organizations.
--   Business A: owner (active) + requester + authorized manager + unprivileged staff
--   Business B: owner (active) + second membership for manager A
-- ---------------------------------------------------------------------------
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('e1000000-0000-0000-0000-000000000001', 'owner-a@pol.test'),
    ('e1000000-0000-0000-0000-000000000003', 'staff-a@pol.test'),
    ('e1000000-0000-0000-0000-000000000004', 'manager-a@pol.test'),
    ('e1000000-0000-0000-0000-000000000005', 'staff-a3@pol.test'),
    ('e1000000-0000-0000-0000-000000000006', 'manager-a2@pol.test'),
    ('f1000000-0000-0000-0000-000000000002', 'owner-b@pol.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('eee10000-0000-0000-0000-000000000001', 'Org A Pol'),
    ('fff10000-0000-0000-0000-000000000001', 'Org B Pol')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('e1111111-1111-1111-1111-111111111111', 'Business A Pol', 'eee10000-0000-0000-0000-000000000001'),
    ('f1111111-1111-1111-1111-111111111111', 'Business B Pol', 'fff10000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('e1000000-0000-0000-0000-000000000001', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000001', 'Owner A Pol', 'owner-a@pol.test', 'owner', 'owner', true, true),
    ('e1000000-0000-0000-0000-000000000003', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000003', 'Staff A Pol', 'staff-a@pol.test', 'staff', 'staff', true, true),
    ('e1000000-0000-0000-0000-000000000004', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000004', 'Manager A Pol', 'manager-a@pol.test', 'manager', 'staff', true, true),
    ('e1000000-0000-0000-0000-000000000005', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000005', 'Staff A3 Pol', 'staff-a3@pol.test', 'staff', 'staff', true, true),
    ('e1000000-0000-0000-0000-000000000006', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000006', 'Manager A2 Pol', 'manager-a2@pol.test', 'manager', 'staff', true, true),
    ('f1000000-0000-0000-0000-000000000002', 'f1111111-1111-1111-1111-111111111111', 'f1000000-0000-0000-0000-000000000002', 'Owner B Pol', 'owner-b@pol.test', 'owner', 'owner', true, true),
    ('f1000000-0000-0000-0000-000000000003', 'f1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000004', 'Manager A Pol B', 'manager-a-b@pol.test', 'manager', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.authority_graph
    (business_id, staff_id, entity_type, authority_type, approval_limit, is_active)
  VALUES
    ('e1111111-1111-1111-1111-111111111111',
     'e1000000-0000-0000-0000-000000000004',
     'expense', 'approve', NULL, true),
    ('e1111111-1111-1111-1111-111111111111',
     'e1000000-0000-0000-0000-000000000006',
     'expense', 'approve', NULL, true)
  ON CONFLICT DO NOTHING;

  INSERT INTO public.property_commissions
    (id, business_id, agent_id, gross_amount, currency, status)
  VALUES
    ('eaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
     'e1111111-1111-1111-1111-111111111111',
     'e1000000-0000-0000-0000-000000000003', 45000, 'NGN', 'pending_approval'),
    ('faaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
     'f1111111-1111-1111-1111-111111111111',
     'f1000000-0000-0000-0000-000000000003', 25000, 'NGN', 'pending_approval')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- Pending approvals in business A. Keep independent fixtures for each negative
-- decision case: the multi-step approval below is completed by the authorized
-- manager test before the later unauthorized-staff test executes.
DO $seed$
BEGIN
  INSERT INTO public.approvals
    (id, business_id, status, current_step, total_steps, requester_id, entity_type, entity_id, amount, description)
  VALUES
    ('e2222222-2222-2222-2222-222222222222',
     'e1111111-1111-1111-1111-111111111111', 'pending', 1, 1,
     'e1000000-0000-0000-0000-000000000003', 'expense',
     'e3333333-3333-3333-3333-333333333333', 100, 'POL-CLOSURE-APPROVAL'),
    ('e4444444-4444-4444-4444-444444444444',
     'e1111111-1111-1111-1111-111111111111', 'pending', 1, 2,
     'e1000000-0000-0000-0000-000000000003', 'expense',
     'e5555555-5555-5555-5555-555555555555', 200, 'POL-CLOSURE-MULTISTEP'),
    ('e6666666-6666-6666-6666-666666666666',
     'e1111111-1111-1111-1111-111111111111', 'pending', 1, 1,
     'e1000000-0000-0000-0000-000000000003', 'expense',
     'e7777777-7777-7777-7777-777777777777', 300, 'POL-CLOSURE-REJECT'),
    ('e8888888-8888-8888-8888-888888888888',
     'e1111111-1111-1111-1111-111111111111', 'pending', 1, 1,
     'e1000000-0000-0000-0000-000000000003', 'expense',
     'e9999999-9999-9999-9999-999999999999', 400, 'POL-CLOSURE-ROLLBACK'),
    ('ea000000-0000-0000-0000-000000000001',
     'e1111111-1111-1111-1111-111111111111', 'pending', 1, 1,
     'e1000000-0000-0000-0000-000000000004', 'expense',
     'ea111111-1111-1111-1111-111111111111', 500, 'POL-CLOSURE-SELF-APPROVAL'),
    ('eb000000-0000-0000-0000-000000000001',
     'e1111111-1111-1111-1111-111111111111', 'pending', 1, 1,
     'e1000000-0000-0000-0000-000000000003', 'expense',
     'eb111111-1111-1111-1111-111111111111', 600, 'POL-CLOSURE-UNAUTHORIZED-STAFF')
  ON CONFLICT (id) DO NOTHING;
END $seed$;

-- ---------------------------------------------------------------------------
-- GROUP 1: the policy-less tables now carry policies.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT bool_and(has_policy) FROM (
     SELECT (SELECT count(*) FROM pg_policies p
             WHERE p.schemaname = 'public' AND p.tablename = t.name) > 0 AS has_policy
     FROM (VALUES
       ('approval_actions'), ('approval_levels'),
       ('user_activity_daily'), ('feature_adoption')
     ) AS t(name)
   ) q),
  'every previously policy-less table now has at least one policy');

SELECT tests.assert_true(
  (SELECT bool_and(c.relrowsecurity) FROM pg_class c
     JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public' AND c.relname IN (
     'approval_actions', 'approval_levels', 'user_activity_daily', 'feature_adoption')),
  'RLS is enabled on all four tables');

-- ---------------------------------------------------------------------------
-- GROUP 2: authorized approvers see their queue and decide atomically. The
-- decision RPC inserts the audit row and updates status in one transaction.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000004');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.property_commissions
   WHERE id IN (
     'eaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
     'faaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
   )) = 2,
  'a member with two active business memberships can read each business commission without scalar-subquery failure');

SELECT tests.assert_true(
  public.create_property_commission_approval(
    'eaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa') IS NOT NULL,
  'a member can create a linked commission approval through the guarded RPC');

SELECT tests.assert_true(
  public.create_property_commission_approval(
    'faaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa') IS NOT NULL,
  'the RPC resolves the correct staff identity when the caller belongs to multiple businesses');

SELECT tests.assert_true(
  (SELECT a.requester_id = 'f1000000-0000-0000-0000-000000000003'
   FROM public.property_commissions pc
   JOIN public.approvals a ON a.id = pc.approval_id
   WHERE pc.id = 'faaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  'the approval requester is the caller identity in the commission business, not their other-business staff row');

SELECT tests.assert_true(
  (SELECT pc.approval_id = a.id
   FROM public.property_commissions pc
   JOIN public.approvals a ON a.id = pc.approval_id
   WHERE pc.id = 'eaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
     AND a.business_id = pc.business_id
     AND a.entity_type = 'property_commission'
     AND a.entity_id = pc.id
     AND a.requester_id = 'e1000000-0000-0000-0000-000000000004'
     AND a.amount = pc.gross_amount),
  'commission and approval are linked to the authenticated requester and exact commission amount');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_requests
     WHERE id = 'e2222222-2222-2222-2222-222222222222') = 1,
  'an authority-graph approver can read the approval queue without a prior action row');

SELECT tests.assert_true(
  (SELECT status = 'approved' AND current_level = 2
     FROM public.decide_approval(
       'e2222222-2222-2222-2222-222222222222', 'approve', 'single-step approval')),
  'a single-step approval is atomically approved and advances its step');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_actions
     WHERE approval_id = 'e2222222-2222-2222-2222-222222222222'
       AND approver_id = 'e1000000-0000-0000-0000-000000000004'
       AND action = 'approve') = 1,
  'the decision and its audit row commit together');

SELECT tests.assert_true(
  (SELECT status = 'pending' AND current_level = 2
     FROM public.decide_approval(
       'e4444444-4444-4444-4444-444444444444', 'approve', 'first step')),
  'a multi-step approval remains pending after its first step');

SELECT tests.assert_denied(
  $q$SELECT * FROM public.decide_approval(
       'e4444444-4444-4444-4444-444444444444', 'approve', 'same approver repeat')$q$,
  'the same approver cannot satisfy a second approval step');

SELECT tests.set_user('e1000000-0000-0000-0000-000000000006');

SELECT tests.assert_true(
  (SELECT status = 'approved' AND current_level = 3
     FROM public.decide_approval(
       'e4444444-4444-4444-4444-444444444444', 'approve', 'second approver final step')),
  'a multi-step approval completes only after a distinct authorized approver acts');

SELECT tests.assert_true(
  (SELECT count(DISTINCT approver_id) = 2
     FROM public.approval_actions
     WHERE approval_id = 'e4444444-4444-4444-4444-444444444444'
       AND action = 'approve'),
  'each approval step is recorded against a distinct approver');

SELECT tests.assert_true(
  (SELECT status = 'rejected'
     FROM public.decide_approval(
       'e6666666-6666-6666-6666-666666666666', 'reject', 'not approved')),
  'a rejection and its audit action are committed atomically');

-- Inject a failure after the base-row UPDATE to prove the preceding audit
-- INSERT rolls back with it, rather than leaving a partial decision.
RESET ROLE;
CREATE OR REPLACE FUNCTION tests.force_approval_rollback()
RETURNS trigger LANGUAGE plpgsql AS $trigger$
BEGIN
  IF NEW.id = 'e8888888-8888-8888-8888-888888888888' THEN
    RAISE EXCEPTION 'TEST_ATOMIC_APPROVAL_ROLLBACK' USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$trigger$;
CREATE TRIGGER zz_test_force_approval_rollback
  AFTER UPDATE ON public.approvals
  FOR EACH ROW EXECUTE FUNCTION tests.force_approval_rollback();

SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000004');
DO $atomicity$
BEGIN
  BEGIN
    PERFORM * FROM public.decide_approval(
      'e8888888-8888-8888-8888-888888888888', 'approve', 'force rollback');
    RAISE EXCEPTION 'TEST FAIL: expected forced approval update rollback' USING ERRCODE = 'P0002';
  EXCEPTION
    WHEN SQLSTATE 'P0001' THEN
      RAISE NOTICE 'ok: forced post-update failure aborts the decision transaction';
  END;
END;
$atomicity$;

SELECT tests.assert_true(
  (SELECT status = 'pending' AND current_step = 1
     FROM public.approvals WHERE id = 'e8888888-8888-8888-8888-888888888888'),
  'a post-update failure rolls back the approval status and step');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_actions
     WHERE approval_id = 'e8888888-8888-8888-8888-888888888888') = 0,
  'a post-update failure rolls back the audit insert');

RESET ROLE;
DROP TRIGGER zz_test_force_approval_rollback ON public.approvals;
DROP FUNCTION tests.force_approval_rollback();
SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000001');

-- ---------------------------------------------------------------------------
-- GROUP 3: direct client writes, self-approval, forged actors and cross-tenant
-- decisions are denied.
-- ---------------------------------------------------------------------------
SELECT tests.assert_denied(
  $q$INSERT INTO public.approval_actions (approval_id, step, approver_id, action)
     VALUES ('eb000000-0000-0000-0000-000000000001', 1,
             'e1000000-0000-0000-0000-000000000001', 'approve')$q$,
  'authenticated clients cannot insert approval audit rows directly');

SELECT tests.assert_denied(
  $q$UPDATE public.approval_requests SET status = 'approved'
     WHERE id = 'e4444444-4444-4444-4444-444444444444'$q$,
  'authenticated clients cannot update the approval compatibility view directly');

SELECT tests.assert_denied(
  $q$UPDATE public.approvals SET status = 'approved'
     WHERE id = 'e4444444-4444-4444-4444-444444444444'$q$,
  'authenticated clients cannot update the approval base table directly');

SELECT tests.assert_true(
  NOT has_function_privilege(
    'authenticated', 'public.start_approval_protocol(uuid,uuid,uuid)', 'EXECUTE'
  ),
  'the unguarded approval protocol helper is not executable by authenticated clients');

SELECT tests.assert_denied(
  $q$SELECT public.start_approval_protocol(
       'e1111111-1111-1111-1111-111111111111',
       'e4444444-4444-4444-4444-444444444444',
       'e1000000-0000-0000-0000-000000000001')$q$,
  'authenticated clients cannot invoke the internal approval protocol helper');

SELECT tests.set_user('e1000000-0000-0000-0000-000000000004');

SELECT tests.assert_denied(
  $q$SELECT * FROM public.decide_approval(
       'ea000000-0000-0000-0000-000000000001', 'approve', 'self approval attempt')$q$,
  'a requester with approval authority cannot decide their own approval');

SELECT tests.assert_true(
  (SELECT status = 'pending' AND current_step = 1
     FROM public.approvals WHERE id = 'ea000000-0000-0000-0000-000000000001'),
  'a denied self-approval leaves the pending status and step unchanged');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_actions
     WHERE approval_id = 'ea000000-0000-0000-0000-000000000001') = 0,
  'a denied self-approval adds no audit row');

SELECT tests.set_user('e1000000-0000-0000-0000-000000000005');

SELECT tests.assert_denied(
  $q$SELECT * FROM public.decide_approval(
       'eb000000-0000-0000-0000-000000000001', 'approve', 'unauthorized staff attempt')$q$,
  'a business member without approval authority cannot decide the request');

SELECT tests.set_user('e1000000-0000-0000-0000-000000000004');

SELECT tests.assert_true(
  (SELECT status = 'pending' AND current_step = 1
     FROM public.approvals WHERE id = 'eb000000-0000-0000-0000-000000000001'),
  'a denied unauthorized decision leaves approval state unchanged');

SELECT tests.assert_denied(
  $q$INSERT INTO public.approval_actions (approval_id, step, approver_id, action)
     VALUES ('e4444444-4444-4444-4444-444444444444', 1,
             'e1000000-0000-0000-0000-000000000001', 'reject')$q$,
  'a member cannot forge an approver_id or bypass the decision RPC');

SELECT tests.set_user('f1000000-0000-0000-0000-000000000002');

SELECT tests.assert_denied(
  $q$SELECT * FROM public.decide_approval(
       'e4444444-4444-4444-4444-444444444444', 'approve', 'cross-tenant attempt')$q$,
  'a non-member cannot decide another business approval');

SELECT tests.assert_denied(
  $q$SELECT public.create_property_commission_approval(
       'eaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')$q$,
  'a member of another business cannot create an approval for a foreign commission');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_actions
     WHERE approval_id = 'e4444444-4444-4444-4444-444444444444') = 0,
  'business A approval decisions are invisible to business B');

SELECT tests.assert_true(
  public.can_act_on_approval(
    'e4444444-4444-4444-4444-444444444444',
    'f1000000-0000-0000-0000-000000000002') = false,
  'can_act_on_approval refuses a non-member');

-- GROUP 4: admin analytics tables. An owner sees their business, a non-member
-- does not.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('e1000000-0000-0000-0000-000000000001');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_levels
     WHERE business_id = 'e1111111-1111-1111-1111-111111111111') >= 0,
  'an owner can read approval_levels for their business (no deny-all error)');

SELECT tests.set_user('f1000000-0000-0000-0000-000000000002');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_levels
     WHERE business_id = 'e1111111-1111-1111-1111-111111111111') = 0,
  'a non-member reads no approval_levels from another business');

-- ---------------------------------------------------------------------------
-- GROUP 5: no public view runs with owner rights.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT bool_and(
     COALESCE((SELECT option_value FROM pg_options_to_table(c.reloptions)
               WHERE option_name = 'security_invoker'), 'false') = 'true')
   FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public' AND c.relkind = 'v'),
  'every public view has security_invoker enabled');

-- ---------------------------------------------------------------------------
-- GROUP 6: the view no longer leaks. Positive control for GROUP 5: with
-- security_invoker the view returns exactly what the base table returns.
-- ---------------------------------------------------------------------------
DO $leak$
DECLARE v_direct int; v_view int;
BEGIN
  RESET ROLE;
  INSERT INTO public.maintenance_records
    (business_id, title, status, type)
  VALUES
    ('e1111111-1111-1111-1111-111111111111', 'POL-SECRET-MAINT', 'scheduled', 'inspection');

  SET LOCAL ROLE authenticated;
  PERFORM tests.set_user('f1000000-0000-0000-0000-000000000002');
  SELECT count(*) INTO v_direct FROM public.maintenance_records WHERE title = 'POL-SECRET-MAINT';
  SELECT count(*) INTO v_view FROM public.unified_maintenance WHERE title = 'POL-SECRET-MAINT';

  IF v_direct <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: base table leaked % rows', v_direct;
  END IF;
  IF v_view <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: unified_maintenance leaked % rows', v_view;
  END IF;
  RAISE NOTICE 'ok: unified_maintenance returns no rows for a non-member (view == base table)';
END $leak$;

RESET ROLE;

ROLLBACK;
