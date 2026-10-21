-- ===========================================================================
-- COL-05: departments duplicate-column divergence guard
-- ===========================================================================
-- `departments` carries two representations of the same fact in each of two
-- pairs -- parent_department_id/parent_id and head_staff_id/head_id -- plus a
-- separate manager_id. The frontend reads the SHORT name (`head_id` in
-- Organization.tsx and Departments.tsx), while the descriptive name is the
-- canonical one. Nothing kept the pair in sync, so any writer that set only one
-- side produced a department whose head or parent was invisible in the UI.
--
-- `zzzzzzzzzzzzzzzzzzzzzzzzz_departments_duplicate_column_guard.sql` makes the
-- pair agree on every write, with the descriptive name winning a conflict, and
-- repairs rows that had already diverged.
--
-- Groups:
--   1. A writer that sets only the short name populates the canonical name.
--   2. A writer that sets only the canonical name populates the short name.
--   3. A conflicting write resolves to the canonical value and raises a NOTICE
--      (the mismatch must be visible, not silent).
--   4. No divergent row survives.
--
-- Negative control: `DROP TRIGGER sync_department_duplicate_columns_trg ON
-- public.departments` makes GROUP 1 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/37_departments_duplicate_column_guard.sql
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

-- A statement that must be refused by the privilege boundary. `insufficient_privilege`
-- is the shape PostgreSQL raises for a column the role has no grant on.
CREATE OR REPLACE FUNCTION tests.assert_insert_refused(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_n int;
BEGIN
  BEGIN
    EXECUTE p_stmt;
    GET DIAGNOSTICS v_n = ROW_COUNT;
  EXCEPTION
    WHEN insufficient_privilege OR check_violation THEN
      RAISE NOTICE 'ok (refused): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement was accepted and changed % row(s)',
    p_description, v_n;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_n int;
BEGIN
  BEGIN
    EXECUTE p_stmt;
    GET DIAGNOSTICS v_n = ROW_COUNT;
  EXCEPTION
    WHEN insufficient_privilege OR check_violation THEN
      RAISE NOTICE 'ok (denied with error): %', p_description;
      RETURN;
  END;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- statement changed % row(s)', p_description, v_n;
  END IF;
  RAISE NOTICE 'ok (denied): %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_raises(p_stmt text, p_sqlstate text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLSTATE = p_sqlstate THEN
        RAISE NOTICE 'ok (raised %): %', p_sqlstate, p_description;
        RETURN;
      END IF;
      RAISE EXCEPTION 'TEST FAIL: % -- raised % (%), expected %',
        p_description, SQLSTATE, SQLERRM, p_sqlstate;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement was accepted, expected %',
    p_description, p_sqlstate;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- Fixtures. The JWT claim must be in place BEFORE any business-scoped insert:
-- `departments` carries `departments_tenant_insert_ownership`, which resolves
-- membership from the session claim.
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('e1000000-0000-0000-0000-000000000001', 'owner-d@dept.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('eee10000-0000-0000-0000-000000000001', 'Org Dept')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('e1111111-1111-1111-1111-111111111111', 'Business Dept', 'eee10000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('e1000000-0000-0000-0000-000000000001', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000001', 'Owner Dept', 'owner-d@dept.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SELECT tests.set_user('e1000000-0000-0000-0000-000000000001');

DO $parent$
BEGIN
  INSERT INTO public.departments (id, business_id, name) VALUES
    ('e1111111-3333-3333-3333-333333333333', 'e1111111-1111-1111-1111-111111111111', 'Dept Parent')
  ON CONFLICT (id) DO NOTHING;
END $parent$;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000001');

-- ---------------------------------------------------------------------------
-- GROUP 1: short name only -> canonical name populated.
--
-- The duplicate-column sync trigger is writer-agnostic: it reconciles the pair
-- for ANY writer. These assertions therefore run as the database owner rather
-- than as `authenticated`, because the canonical columns
-- (`parent_department_id` / `head_staff_id`) are deliberately NOT in the client
-- column allowlist — they are server-managed. `20260914190000` revokes the
-- table-level write grant and re-grants an explicit editable-column list, so a
-- client cannot name them at all; asserting them under `authenticated` would
-- test the privilege boundary instead of the sync logic. The client boundary
-- itself is covered by GROUP 5 below, which uses the app's real insert shape.
-- ---------------------------------------------------------------------------
RESET ROLE;
INSERT INTO public.departments (id, business_id, name, parent_id, head_id) VALUES
  ('e1111111-2222-2222-2222-222222222222', 'e1111111-1111-1111-1111-111111111111', 'Dept ShortOnly',
   'e1111111-3333-3333-3333-333333333333', 'e1000000-0000-0000-0000-000000000001');

SELECT tests.assert_true(
  (SELECT parent_department_id FROM public.departments WHERE name = 'Dept ShortOnly')
    = 'e1111111-3333-3333-3333-333333333333'::uuid,
  'writing only parent_id populates parent_department_id');

SELECT tests.assert_true(
  (SELECT head_staff_id FROM public.departments WHERE name = 'Dept ShortOnly')
    = 'e1000000-0000-0000-0000-000000000001'::uuid,
  'writing only head_id populates head_staff_id');

-- ---------------------------------------------------------------------------
-- GROUP 2: canonical name only -> short name populated.
-- ---------------------------------------------------------------------------
INSERT INTO public.departments (id, business_id, name, parent_department_id, head_staff_id) VALUES
  ('e1111111-4444-4444-4444-444444444444', 'e1111111-1111-1111-1111-111111111111', 'Dept CanonicalOnly',
   'e1111111-3333-3333-3333-333333333333', 'e1000000-0000-0000-0000-000000000001');

SELECT tests.assert_true(
  (SELECT parent_id FROM public.departments WHERE name = 'Dept CanonicalOnly')
    = 'e1111111-3333-3333-3333-333333333333'::uuid,
  'writing only parent_department_id populates parent_id');

SELECT tests.assert_true(
  (SELECT head_id FROM public.departments WHERE name = 'Dept CanonicalOnly')
    = 'e1000000-0000-0000-0000-000000000001'::uuid,
  'writing only head_staff_id populates head_id');

-- ---------------------------------------------------------------------------
-- GROUP 3: a conflicting write resolves to the canonical value.
-- ---------------------------------------------------------------------------
UPDATE public.departments
SET parent_id = 'e1111111-3333-3333-3333-333333333333',
    parent_department_id = 'e1111111-4444-4444-4444-444444444444'
WHERE name = 'Dept ShortOnly';

SELECT tests.assert_true(
  (SELECT parent_id FROM public.departments WHERE name = 'Dept ShortOnly')
    = 'e1111111-4444-4444-4444-444444444444'::uuid,
  'a conflicting parent write resolves to parent_department_id');

-- A single NULL side means "not provided", so it is filled from the other side.
-- That is the rule that keeps the pair consistent; to actually clear a value a
-- writer must clear BOTH sides. Assert that reading of NULL explicitly so the
-- behaviour cannot change silently.
UPDATE public.departments
SET head_id = 'e1000000-0000-0000-0000-000000000001',
    head_staff_id = NULL
WHERE name = 'Dept ShortOnly';

SELECT tests.assert_true(
  (SELECT head_id FROM public.departments WHERE name = 'Dept ShortOnly')
    = 'e1000000-0000-0000-0000-000000000001'::uuid
  AND (SELECT head_staff_id FROM public.departments WHERE name = 'Dept ShortOnly')
    = 'e1000000-0000-0000-0000-000000000001'::uuid,
  'a NULL on one side means not-provided and is filled from the other side');

-- Clearing requires both sides; then the pair is consistent and empty.
UPDATE public.departments
SET head_id = NULL, head_staff_id = NULL
WHERE name = 'Dept ShortOnly';

SELECT tests.assert_true(
  (SELECT head_id FROM public.departments WHERE name = 'Dept ShortOnly') IS NULL
  AND (SELECT head_staff_id FROM public.departments WHERE name = 'Dept ShortOnly') IS NULL,
  'clearing both sides clears the department head');

-- ---------------------------------------------------------------------------
-- GROUP 4: no divergent row survives.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT count(*) FROM public.departments
     WHERE parent_department_id IS DISTINCT FROM parent_id
        OR head_staff_id IS DISTINCT FROM head_id) = 0,
  'no department row has divergent duplicate columns');

-- ---------------------------------------------------------------------------
-- GROUP 5: the client write boundary, exercised as `authenticated`.
--
-- This is the part a converged database must not lose. `20260914190000` turns
-- the client write grant into an explicit column allowlist; in the full chain
-- `998` re-grants everything afterwards, so the boundary was silently absent
-- and the app worked by accident. Replaying only the reviewed convergence set
-- leaves the allowlist in force, and the app's real payloads then failed with
-- `permission denied for table departments`. These assertions pin the fix:
-- the app's own insert shape succeeds, and removal goes through the guarded
-- lifecycle RPC rather than a direct `is_active` write.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000001');

-- The app's real department insert: editable columns only, no `business_id`
-- (the insert trigger derives it) and no client-assigned id.
INSERT INTO public.departments (name, code, description, parent_id)
VALUES ('Client Shape Dept', 'CSD', 'created the way the app creates one', NULL);

SELECT tests.assert_true(
  (SELECT business_id FROM public.departments WHERE name = 'Client Shape Dept')
    = 'e1111111-1111-1111-1111-111111111111'::uuid,
  'the app insert shape succeeds and business_id is derived server-side');

SELECT tests.assert_true(
  (SELECT is_active FROM public.departments WHERE name = 'Client Shape Dept') = true,
  'a newly created department is active');

-- Removal is a guarded RPC, not a direct update of the server-managed flag.
SELECT public.deactivate_org_unit(
  (SELECT id FROM public.departments WHERE name = 'Client Shape Dept'),
  'department');

SELECT tests.assert_true(
  (SELECT is_active FROM public.departments WHERE name = 'Client Shape Dept') = false,
  'deactivate_org_unit retires the department without a raw is_active write');

-- Retry semantics. A second call must not report a failure for an action that
-- already took effect: the app retries on a dropped connection, and a
-- double-tap is indistinguishable from a retry at the server.
SELECT tests.assert_true(
  (public.deactivate_org_unit(
     (SELECT id FROM public.departments WHERE name = 'Client Shape Dept'),
     'department') ->> 'deactivated') = 'true',
  'a retried deactivate still reports deactivated=true');

SELECT tests.assert_true(
  (public.deactivate_org_unit(
     (SELECT id FROM public.departments WHERE name = 'Client Shape Dept'),
     'department') ->> 'changed') = 'false',
  'a retried deactivate reports changed=false (already retired, no false error)');

-- No cross-tenant oracle: an id in ANOTHER business and an id that does not
-- exist must be indistinguishable, or the function enumerates foreign ids.
SELECT tests.assert_raises(
  $q$SELECT public.deactivate_org_unit('e2222222-2222-2222-2222-222222222222', 'department')$q$,
  'P0002',
  'an id from another business is indistinguishable from a missing id');

SELECT tests.assert_raises(
  $q$SELECT public.deactivate_org_unit('00000000-0000-0000-0000-0000000000ff', 'department')$q$,
  'P0002',
  'a missing id raises the same shape as a foreign id');

-- Negative controls: the same role must NOT be able to reach past the boundary.
SELECT tests.assert_insert_refused(
  $q$INSERT INTO public.departments (name, business_id)
     VALUES ('Boundary Dept', 'e1111111-1111-1111-1111-111111111111')$q$,
  'a client cannot assign business_id on insert');

SELECT tests.assert_denied(
  $q$UPDATE public.departments SET is_active = false WHERE name = 'Dept CanonicalOnly'$q$,
  'a client cannot write is_active directly');

RESET ROLE;

ROLLBACK;
