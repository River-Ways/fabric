-- ============================================================================
-- Regression: platform activity writer must enforce caller tenant membership.
-- The old SECURITY DEFINER body accepted arbitrary p_business_id values.
-- ============================================================================

BEGIN;
CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.activity_assert(p_ok boolean, p_message text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_ok IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: %', p_message;
  END IF;
  RAISE NOTICE 'ok: %', p_message;
END;
$$;

CREATE OR REPLACE FUNCTION tests.activity_set_claims(p_sub uuid, p_role text)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config(
    'request.jwt.claims',
    CASE WHEN p_role IS NULL THEN '{}'
         ELSE jsonb_build_object('role', p_role, 'sub', p_sub)::text
    END,
    false
  );
$$;

CREATE OR REPLACE FUNCTION tests.activity_read_event(p_id bigint)
RETURNS TABLE(actor_id uuid, business_id uuid)
LANGUAGE sql SECURITY DEFINER SET search_path = public, pg_temp AS $$
  SELECT e.actor_id, e.business_id
  FROM public.platform_activity_events e
  WHERE e.id = p_id;
$$;

CREATE OR REPLACE FUNCTION tests.activity_assert_denied(p_business_id uuid)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    PERFORM public.emit_platform_activity(
      'security.tenant_forgery_probe', 'security-test', p_business_id
    );
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok (denied): cross-tenant or unauthenticated event emission';
    RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: unauthorized activity event was accepted';
END;
$$;

GRANT USAGE ON SCHEMA tests TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, service_role;

DO $fixtures$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('c1000000-0000-4000-8000-000000000001', 'activity-owner-a@probe.test'),
    ('c1000000-0000-4000-8000-000000000002', 'activity-owner-b@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('c2000000-0000-4000-8000-000000000001', 'Activity Org A'),
    ('c2000000-0000-4000-8000-000000000002', 'Activity Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('c3000000-0000-4000-8000-000000000001', 'Activity Business A', 'c2000000-0000-4000-8000-000000000001'),
    ('c3000000-0000-4000-8000-000000000002', 'Activity Business B', 'c2000000-0000-4000-8000-000000000002')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff
    (id, business_id, user_id, name, email, role, member_kind, is_active, active)
  VALUES
    ('c4000000-0000-4000-8000-000000000001', 'c3000000-0000-4000-8000-000000000001',
     'c1000000-0000-4000-8000-000000000001', 'Activity Owner A', 'activity-owner-a@probe.test',
     'owner', 'owner', true, true),
    ('c4000000-0000-4000-8000-000000000002', 'c3000000-0000-4000-8000-000000000002',
     'c1000000-0000-4000-8000-000000000002', 'Activity Owner B', 'activity-owner-b@probe.test',
     'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END;
$fixtures$;

SET LOCAL ROLE authenticated;

-- A's authenticated identity can emit for A; the actor is server-derived.
SELECT tests.activity_set_claims(
  'c1000000-0000-4000-8000-000000000001', 'authenticated'
);
DO $own_business$
DECLARE v_id bigint; v_actor uuid; v_business uuid;
BEGIN
  v_id := public.emit_platform_activity(
    'security.own_business_probe', 'security-test',
    'c3000000-0000-4000-8000-000000000001'
  );
  SELECT actor_id, business_id INTO v_actor, v_business
  FROM tests.activity_read_event(v_id);
  PERFORM tests.activity_assert(v_id IS NOT NULL, 'member can emit activity for own business');
  PERFORM tests.activity_assert(
    v_actor = 'c1000000-0000-4000-8000-000000000001',
    'actor identity is derived from auth.uid()'
  );
  PERFORM tests.activity_assert(
    v_business = 'c3000000-0000-4000-8000-000000000001',
    'event remains scoped to the authorized business'
  );
END;
$own_business$;

-- A cannot forge an event into B, even though the function is SECURITY DEFINER.
SELECT tests.activity_assert_denied('c3000000-0000-4000-8000-000000000002');

-- An authenticated database role without a subject is not silently treated as
-- a trusted internal caller.
SELECT tests.activity_set_claims(NULL, 'authenticated');
SELECT tests.activity_assert_denied('c3000000-0000-4000-8000-000000000001');

-- Global events are still available to a signed-in user without a tenant id.
SELECT tests.activity_set_claims(
  'c1000000-0000-4000-8000-000000000001', 'authenticated'
);
SELECT tests.activity_assert(
  public.emit_platform_activity('user.activity_global_probe') IS NOT NULL,
  'authenticated user may emit a global event with no business id'
);

RESET ROLE;

-- Trusted Edge Function/system path remains available across tenant boundaries.
SET LOCAL ROLE service_role;
SELECT tests.activity_set_claims(NULL, 'service_role');
SELECT tests.activity_assert(
  public.emit_platform_activity(
    'system.activity_service_probe', 'security-test',
    'c3000000-0000-4000-8000-000000000002'
  ) IS NOT NULL,
  'service_role may emit a server event for a business without a user subject'
);

RESET ROLE;
ROLLBACK;
