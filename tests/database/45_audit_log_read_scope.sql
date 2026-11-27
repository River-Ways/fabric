-- ===========================================================================
-- Audit log confidentiality and integrity boundary
-- ===========================================================================
-- Proves:
--   1. Ordinary staff and managers cannot read audit history.
--   2. Owners and admins can read audit history for their own business only.
--   3. Clients cannot forge or rewrite audit records through direct table DML.
--   4. The authenticated record_audit() SECURITY DEFINER path still writes.
-- ===========================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_results_eq(
  p_query text, p_expected text[], p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_actual text[];
BEGIN
  EXECUTE format('SELECT array_agg((x)::text) FROM (%s) AS q(x)', p_query)
    INTO v_actual;
  IF COALESCE(v_actual, ARRAY[]::text[]) IS DISTINCT FROM COALESCE(p_expected, ARRAY[]::text[]) THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, v_actual;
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
  RAISE EXCEPTION 'TEST FAIL: % -- statement was permitted', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('45100000-0000-0000-0000-000000000001', 'owner-a@audit.test'),
    ('45100000-0000-0000-0000-000000000002', 'admin-a@audit.test'),
    ('45100000-0000-0000-0000-000000000003', 'manager-a@audit.test'),
    ('45100000-0000-0000-0000-000000000004', 'staff-a@audit.test'),
    ('45200000-0000-0000-0000-000000000001', 'owner-b@audit.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('45300000-0000-0000-0000-000000000001', 'Audit Org A'),
    ('45300000-0000-0000-0000-000000000002', 'Audit Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('45400000-0000-0000-0000-000000000001', 'Audit Business A', '45300000-0000-0000-0000-000000000001'),
    ('45400000-0000-0000-0000-000000000002', 'Audit Business B', '45300000-0000-0000-0000-000000000002')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff
    (id, business_id, user_id, name, email, role, member_kind, is_active, active)
  VALUES
    ('45500000-0000-0000-0000-000000000001', '45400000-0000-0000-0000-000000000001', '45100000-0000-0000-0000-000000000001', 'Owner A', 'owner-a@audit.test', 'owner', 'owner', true, true),
    ('45500000-0000-0000-0000-000000000002', '45400000-0000-0000-0000-000000000001', '45100000-0000-0000-0000-000000000002', 'Admin A', 'admin-a@audit.test', 'admin', 'staff', true, true),
    ('45500000-0000-0000-0000-000000000003', '45400000-0000-0000-0000-000000000001', '45100000-0000-0000-0000-000000000003', 'Manager A', 'manager-a@audit.test', 'manager', 'staff', true, true),
    ('45500000-0000-0000-0000-000000000004', '45400000-0000-0000-0000-000000000001', '45100000-0000-0000-0000-000000000004', 'Staff A', 'staff-a@audit.test', 'staff', 'staff', true, true),
    ('45600000-0000-0000-0000-000000000001', '45400000-0000-0000-0000-000000000002', '45200000-0000-0000-0000-000000000001', 'Owner B', 'owner-b@audit.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.audit_logs
    (id, business_id, user_id, action, entity_type, entity_id, metadata)
  VALUES
    ('45700000-0000-0000-0000-000000000001', '45400000-0000-0000-0000-000000000001', '45100000-0000-0000-0000-000000000001', 'update', 'invoice', 'A-1', '{"fixture":true}'),
    ('45700000-0000-0000-0000-000000000002', '45400000-0000-0000-0000-000000000002', '45200000-0000-0000-0000-000000000001', 'update', 'invoice', 'B-1', '{"fixture":true}')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- There must be exactly one SELECT policy. PostgreSQL combines permissive
-- policies with OR, so one broad legacy policy would reopen the data exposure.
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM pg_policies WHERE schemaname = ''public'' AND tablename = ''audit_logs'' AND cmd = ''SELECT''',
  ARRAY['1'], 'audit_logs has exactly one SELECT policy after lockdown');

-- The read and write grants are part of the security boundary.
SELECT tests.assert_results_eq(
  'SELECT has_table_privilege(''authenticated'', ''public.audit_logs'', ''INSERT'')',
  ARRAY['false'], 'authenticated clients cannot insert audit rows directly');
SELECT tests.assert_results_eq(
  'SELECT has_table_privilege(''authenticated'', ''public.audit_logs'', ''UPDATE'')',
  ARRAY['false'], 'authenticated clients cannot rewrite audit rows directly');
SELECT tests.assert_results_eq(
  'SELECT has_table_privilege(''authenticated'', ''public.audit_logs'', ''DELETE'')',
  ARRAY['false'], 'authenticated clients cannot delete audit rows directly');

SET LOCAL ROLE authenticated;

SELECT tests.set_user('45100000-0000-0000-0000-000000000004');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.audit_logs WHERE business_id = ''45400000-0000-0000-0000-000000000001''',
  ARRAY['0'], 'ordinary staff cannot read their business audit history');
SELECT tests.assert_denied(
  $q$INSERT INTO public.audit_logs (business_id, user_id, action, entity_type)
     VALUES ('45400000-0000-0000-0000-000000000001',
             '45100000-0000-0000-0000-000000000004', 'delete', 'staff')$q$,
  'ordinary staff cannot forge an audit row');

SELECT tests.set_user('45100000-0000-0000-0000-000000000003');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.audit_logs WHERE business_id = ''45400000-0000-0000-0000-000000000001''',
  ARRAY['0'], 'managers cannot read audit history reserved for owners and admins');

-- The existing SECURITY DEFINER RPC remains the only authenticated write path.
SELECT public.record_audit(
  '45400000-0000-0000-0000-000000000001',
  '45100000-0000-0000-0000-000000000003',
  'create', 'audit_test', 'rpc-write', NULL, '{"source":"test"}'
);

SELECT tests.set_user('45100000-0000-0000-0000-000000000002');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.audit_logs WHERE business_id = ''45400000-0000-0000-0000-000000000001''',
  ARRAY['2'], 'business admin can read existing and RPC-written audit rows');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.audit_logs WHERE business_id = ''45400000-0000-0000-0000-000000000002''',
  ARRAY['0'], 'business admin cannot read another business audit history');

SELECT tests.set_user('45100000-0000-0000-0000-000000000001');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.audit_logs WHERE business_id = ''45400000-0000-0000-0000-000000000001''',
  ARRAY['2'], 'business owner can read their own business audit history');

SELECT tests.set_user('45200000-0000-0000-0000-000000000001');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.audit_logs WHERE business_id = ''45400000-0000-0000-0000-000000000002''',
  ARRAY['1'], 'second business owner can read their own business audit history');

RESET ROLE;
ROLLBACK;
