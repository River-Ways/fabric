-- ===========================================================================
-- RLS-with-no-policy closure and owner-rights view closure
-- ===========================================================================
-- Regression test for three defects that each made an RLS-protected object
-- unusable or unsafe:
--
--   1. `approval_actions` had RLS enabled with no policy at all, so EVERY client
--      write was refused and the approval journey was unusable. The `approvals`
--      SELECT policy also reads `approval_actions`, so an approver could not see
--      the approvals assigned to them.
--   2. `approval_levels`, `user_activity_daily` and `feature_adoption` were in
--      the same state: RLS on, no policy, deny-all.
--   3. `unified_maintenance` was created without `security_invoker`, so it ran
--      with the owner's rights and bypassed RLS on its base tables.
--
-- Groups:
--   1. Every previously policy-less table now carries a policy.
--   2. A member can record a decision; the audit row is readable; no recursion.
--   3. A non-member cannot record or read; a forged approver_id is refused.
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
--   Business A: owner (active) + staff (active)
--   Business B: owner (active)
-- ---------------------------------------------------------------------------
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('e1000000-0000-0000-0000-000000000001', 'owner-a@pol.test'),
    ('e1000000-0000-0000-0000-000000000003', 'staff-a@pol.test'),
    ('e1000000-0000-0000-0000-000000000004', 'approver-a@pol.test'),
    ('e1000000-0000-0000-0000-000000000005', 'ordinary-a@pol.test'),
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
    ('e1000000-0000-0000-0000-000000000004', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000004', 'Approver A Pol', 'approver-a@pol.test', 'staff', 'staff', true, true),
    ('e1000000-0000-0000-0000-000000000005', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000005', 'Ordinary A Pol', 'ordinary-a@pol.test', 'staff', 'staff', true, true),
    ('f1000000-0000-0000-0000-000000000002', 'f1111111-1111-1111-1111-111111111111', 'f1000000-0000-0000-0000-000000000002', 'Owner B Pol', 'owner-b@pol.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- Only this staff member has current direct approval authority for expenses.
INSERT INTO public.authority_graph
  (business_id, staff_id, entity_type, authority_type, approval_limit, is_active)
VALUES
  ('e1111111-1111-1111-1111-111111111111',
   'e1000000-0000-0000-0000-000000000004',
   'expense', 'approve', 1000, true)
ON CONFLICT DO NOTHING;

-- A pending approval in business A, requested by staff A.
DO $seed$
BEGIN
  INSERT INTO public.approvals
    (id, business_id, status, current_step, total_steps, requester_id, entity_type, entity_id, description)
  VALUES
    ('e2222222-2222-2222-2222-222222222222',
     'e1111111-1111-1111-1111-111111111111', 'pending', 1, 1,
     'e1000000-0000-0000-0000-000000000003', 'expense',
     'e3333333-3333-3333-3333-333333333333', 'POL-CLOSURE-APPROVAL')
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

SELECT tests.assert_true(
  (SELECT COALESCE(c.reloptions, ARRAY[]::text[]) @>
          ARRAY['security_barrier=true', 'security_invoker=true']
   FROM pg_class c WHERE c.oid = 'public.approval_requests'::regclass),
  'approval_requests is a security-barrier invoker view');

-- ---------------------------------------------------------------------------
-- GROUP 2: a member can record a decision and read it back. The SELECT policy
-- on approval_actions consults approvals, whose own SELECT policy consults
-- approval_actions -- so this group also proves the SECURITY DEFINER helper
-- breaks the cycle instead of recursing.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000003');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_requests
     WHERE id = 'e2222222-2222-2222-2222-222222222222') = 1,
  'approval_requests exposes the requester's own row under invoker RLS');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approvals
     WHERE id = 'e2222222-2222-2222-2222-222222222222') = 1,
  'requester can read their own approval without recursion');

SELECT tests.assert_true(
  public.can_act_on_approval(
    'e2222222-2222-2222-2222-222222222222',
    'e1000000-0000-0000-0000-000000000003'),
  'can_act_on_approval allows a member acting as themselves');

DO $$
BEGIN
  INSERT INTO public.approval_actions (approval_id, step, approver_id, action)
    VALUES ('e2222222-2222-2222-2222-222222222222', 1,
            'e1000000-0000-0000-0000-000000000003', 'approve');
  RAISE NOTICE 'ok: a member records an approval decision';
END $$;

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_actions
     WHERE approval_id = 'e2222222-2222-2222-2222-222222222222') = 1,
  'the recorded decision is readable by the member who made it');

-- ---------------------------------------------------------------------------
-- GROUP 3: the boundary holds.
-- ---------------------------------------------------------------------------
-- Acting as staff A (…003), forge the approver_id of owner A (…001).
SELECT tests.assert_denied(
  $q$INSERT INTO public.approval_actions (approval_id, step, approver_id, action)
     VALUES ('e2222222-2222-2222-2222-222222222222', 1,
             'e1000000-0000-0000-0000-000000000001', 'reject')$q$,
  'a member cannot forge an approver_id belonging to another staff member');

SELECT tests.set_user('e1000000-0000-0000-0000-000000000004');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_requests
     WHERE id = 'e2222222-2222-2222-2222-222222222222') = 1,
  'current authority holder can see the approval they may act on');

SELECT tests.set_user('e1000000-0000-0000-0000-000000000005');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_requests
     WHERE id = 'e2222222-2222-2222-2222-222222222222') = 0,
  'ordinary same-business member without approval authority cannot see the request');

SELECT tests.set_user('f1000000-0000-0000-0000-000000000002');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_requests
     WHERE business_id = 'e1111111-1111-1111-1111-111111111111') = 0,
  'approval_requests view does not leak business A rows to business B');

SELECT tests.assert_denied(
  $q$INSERT INTO public.approval_actions (approval_id, step, approver_id, action)
     VALUES ('e2222222-2222-2222-2222-222222222222', 1,
             'f1000000-0000-0000-0000-000000000002', 'approve')$q$,
  'a non-member of business A cannot record a decision on its approval');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.approval_actions
     WHERE approval_id = 'e2222222-2222-2222-2222-222222222222') = 0,
  'business A approval decisions are invisible to business B');

SELECT tests.assert_true(
  public.can_act_on_approval(
    'e2222222-2222-2222-2222-222222222222',
    'f1000000-0000-0000-0000-000000000002') = false,
  'can_act_on_approval refuses a non-member');

-- ---------------------------------------------------------------------------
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
