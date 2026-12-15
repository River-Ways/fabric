-- ============================================
-- Export authorization — runtime context (P0-3 follow-up)
-- ============================================
-- Proves the export authorization helpers resolve the CALLER'S identity, and
-- that resolving them through a client without the caller's jwt denies
-- everyone — the defect that made every export fail, including an owner's.
--
-- Defect under test (merged P0-3 work):
--   `export-business-data` built ONE client with SUPABASE_SERVICE_ROLE_KEY and
--   called `get_current_staff()` / `can_export_business_data()` on it. Both
--   resolve through `auth.uid()`, which is NULL without a jwt, so
--   `get_current_staff()` returned zero rows and the function answered
--   "Business membership required" (403) for every caller.
--
-- Negative control: running the same probe with no jwt claim reinstates the
-- defect and makes GROUP 2 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/40_export_runtime_context.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_claims(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    CASE WHEN p_user_uuid IS NULL THEN NULL
         ELSE json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text
    END, false);
$$;

-- ---------- fixture: one business, one owner, one plain staff ----------
DO $fixture$
DECLARE
  v_org uuid := 'a0000000-0000-4000-8000-000000000001';
  v_biz uuid := 'a0000000-0000-4000-8000-000000000002';
  v_biz2 uuid := 'a0000000-0000-4000-8000-000000000003';
  v_owner uuid := 'a0000000-0000-4000-8000-000000000004';
  v_staff uuid := 'a0000000-0000-4000-8000-000000000005';
  v_multi uuid := 'a0000000-0000-4000-8000-000000000006';
  v_manager uuid := 'a0000000-0000-4000-8000-000000000007';
  v_team_lead uuid := 'a0000000-0000-4000-8000-000000000008';
BEGIN
  -- data_exports.user_id references auth.users, so the identities used as
  -- memberships below must exist as auth users before the export rows are
  -- inserted (see 30_export_authorization.sql for the same fixture shape).
  INSERT INTO auth.users (id, email) VALUES
    (v_owner,   'runtime.owner@probe.test'),
    (v_staff,   'runtime.staff@probe.test'),
    (v_multi,   'runtime.multi@probe.test'),
    (v_manager, 'runtime.manager@probe.test'),
    (v_team_lead, 'runtime.teamlead@probe.test')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'ExportRuntimeOrg')
    ON CONFLICT (id) DO NOTHING;
  -- data_exports.user_id carries an FK to auth.users(id). Without these rows the
  -- GROUP 5 insert fails with a foreign-key violation before the assertion it
  -- exists for can run -- which is why this suite could never pass. Same seed
  -- shape as 04/43.
  INSERT INTO auth.users (id, email) VALUES
    (v_owner, 'runtime.owner@probe.test'),
    (v_staff, 'runtime.staff@probe.test'),
    (v_multi, 'runtime.multi@probe.test'),
    (v_manager, 'runtime.manager@probe.test'),
    (v_team_lead, 'runtime.teamlead@probe.test')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz, 'ExportRuntimeBiz', v_org),
    (v_biz2, 'ExportRuntimeBiz2', v_org)
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, active, is_active) VALUES
    ('a0000000-0000-4000-8000-00000000000a', v_biz,  v_owner, 'Runtime Owner', 'runtime.owner@probe.test', 'owner', true, true),
    ('a0000000-0000-4000-8000-00000000000b', v_biz,  v_staff, 'Runtime Staff', 'runtime.staff@probe.test', 'staff', true, true),
    ('a0000000-0000-4000-8000-00000000000e', v_biz, v_manager, 'Runtime Manager', 'runtime.manager@probe.test', 'manager', true, true),
    ('a0000000-0000-4000-8000-00000000000f', v_biz, v_team_lead, 'Runtime Team Lead', 'runtime.teamlead@probe.test', 'team_lead', true, true),
    -- one identity, two memberships: owner of biz, plain staff of biz2
    ('a0000000-0000-4000-8000-00000000000c', v_biz,  v_multi, 'Runtime Multi', 'runtime.multi@probe.test', 'owner', true, true),
    ('a0000000-0000-4000-8000-00000000000d', v_biz2, v_multi, 'Runtime Multi', 'runtime.multi@probe.test', 'staff', true, true)
    ON CONFLICT (id) DO NOTHING;
END
$fixture$;

-- ---------- GROUP 1: the helpers resolve the caller when a jwt IS present ----
DO $g1$
DECLARE v_n int; v_ok boolean;
BEGIN
  PERFORM tests.set_claims('a0000000-0000-4000-8000-000000000004'); -- owner

  SELECT count(*) INTO v_n FROM public.get_current_staff();
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: an authenticated owner resolved % staff rows, expected 1', v_n;
  END IF;
  RAISE NOTICE 'ok: an authenticated owner resolves exactly one membership';

  SELECT public.can_export_business_data('a0000000-0000-4000-8000-000000000002') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: an authenticated owner was denied business export authority';
  END IF;
  RAISE NOTICE 'ok: an authenticated owner holds business export authority';

  PERFORM tests.set_claims('a0000000-0000-4000-8000-000000000005'); -- staff
  SELECT public.can_export_business_data('a0000000-0000-4000-8000-000000000002') INTO v_ok;
  IF v_ok IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: plain staff was granted business export authority';
  END IF;
  RAISE NOTICE 'ok: plain staff is denied business export authority';

  PERFORM tests.set_claims('a0000000-0000-4000-8000-000000000007'); -- manager
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'invoices') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: manager was denied an explicitly exportable invoices module';
  END IF;
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'tasks') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: manager task manage permission did not grant canExport, contrary to hasPermission()';
  END IF;
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'inventory') INTO v_ok;
  IF v_ok IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: manager was granted inventory export without canonical export/manage permission';
  END IF;
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'quotes') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: invoice-module export permission was not applied to quote export';
  END IF;
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'payments') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: invoice-module export permission was not applied to payment export';
  END IF;
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'unknown_entity') INTO v_ok;
  IF v_ok IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: unknown entity type was not denied by default';
  END IF;
  RAISE NOTICE 'ok: entity-level permissions allow invoice-family exports and deny ungranted modules';
  PERFORM tests.set_claims('a0000000-0000-4000-8000-000000000004'); -- owner
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'tasks') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: owner task manage permission did not grant canExport';
  END IF;
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'staff') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: owner staff manage permission did not grant canExport';
  END IF;
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'contacts') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: owner clients manage permission did not grant contact export';
  END IF;
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'invoices') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: owner was denied explicit invoice export permission';
  END IF;
  RAISE NOTICE 'ok: owner scoped exports follow explicit module permissions';
  PERFORM tests.set_claims('a0000000-0000-4000-8000-000000000008'); -- team lead
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'tasks') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: team_lead task manage permission did not grant canExport';
  END IF;
  SELECT public.can_export_scoped_data('a0000000-0000-4000-8000-000000000002', 'projects') INTO v_ok;
  IF v_ok IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: team_lead project edit permission was incorrectly treated as export permission';
  END IF;
  RAISE NOTICE 'ok: team_lead can export managed tasks but not projects without export/manage permission';
END
$g1$;

-- ---------- GROUP 2: NEGATIVE CONTROL — without a jwt nobody resolves -------
-- This is the exact context the old edge function ran in: a service-role
-- client carries no jwt, so `auth.uid()` is NULL. If this group ever stops
-- failing, the defect has been reintroduced (or the helper stopped using
-- auth.uid()) and the probe no longer protects anything.
DO $g2$
DECLARE v_n int; v_ok boolean;
BEGIN
  PERFORM tests.set_claims(NULL); -- service-role style: no jwt

  SELECT count(*) INTO v_n FROM public.get_current_staff();
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: a caller without a jwt resolved % staff rows; the helpers no longer depend on auth.uid()', v_n;
  END IF;
  RAISE NOTICE 'ok (negative control): without a jwt get_current_staff resolves nothing';

  SELECT public.can_export_business_data('a0000000-0000-4000-8000-000000000002') INTO v_ok;
  IF v_ok IS NOT FALSE THEN
    RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: a caller without a jwt obtained export authority';
  END IF;
  RAISE NOTICE 'ok (negative control): without a jwt export authority is denied';
END
$g2$;

-- ---------- GROUP 3: multi-business callers must be scoped explicitly -------
DO $g3$
DECLARE v_n int; v_ok boolean;
BEGIN
  PERFORM tests.set_claims('a0000000-0000-4000-8000-000000000006'); -- owner of A, staff of B

  SELECT count(*) INTO v_n FROM public.get_current_staff();
  IF v_n <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: a two-business caller resolved % rows, expected 2', v_n;
  END IF;
  RAISE NOTICE 'ok: a two-business caller resolves both memberships';

  SELECT public.can_export_business_data('a0000000-0000-4000-8000-000000000002') INTO v_ok;
  IF v_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: the caller''s own owner business was denied';
  END IF;

  SELECT public.can_export_business_data('a0000000-0000-4000-8000-000000000003') INTO v_ok;
  IF v_ok IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: a staff role in the second business obtained export authority';
  END IF;
  RAISE NOTICE 'ok: authority is decided per business, not per identity';
END
$g3$;

-- ---------- GROUP 4: no arbitrary business inference for multi-business users
-- The trigger may infer business_id only for exactly one active membership.
-- For a multi-business identity it must reject an omitted business_id rather
-- than silently attaching the export record to an arbitrary tenant.
DO $g4$
DECLARE
  v_raised boolean := false;
BEGIN
  PERFORM tests.set_claims('a0000000-0000-4000-8000-000000000006'); -- owner of A, staff of B

  BEGIN
    INSERT INTO public.data_exports (business_id, user_id, export_type, entity_type)
    VALUES (NULL, NULL, 'json', 'all');
  EXCEPTION
    WHEN check_violation THEN
      v_raised := true;
  END;

  IF NOT v_raised THEN
    RAISE EXCEPTION 'TEST FAIL: multi-business identity was allowed to infer an arbitrary export business';
  END IF;
  RAISE NOTICE 'ok: multi-business identity must explicitly choose a business for export';
END
$g4$;

-- An explicit, valid membership must remain usable; the selected business is
-- the one requested, not whichever membership happens to sort first.
DO $g5$
DECLARE
  v_biz uuid := 'a0000000-0000-4000-8000-000000000002';
  v_multi uuid := 'a0000000-0000-4000-8000-000000000006';
BEGIN
  PERFORM tests.set_claims(v_multi);
  INSERT INTO public.data_exports (business_id, user_id, export_type, entity_type)
  VALUES (v_biz, v_multi, 'json', 'all');
  RAISE NOTICE 'ok: explicit business selection remains usable for a multi-business identity';
END
$g5$;

-- ---------- GROUP 6: stored artifact reads must use current export authority
-- Storage is a separate API boundary: checking permission only in DataExport.tsx
-- is insufficient because authenticated clients can call Storage directly.
DO $g6$
DECLARE
  v_policy text;
  v_n integer;
BEGIN
  SELECT qual INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'storage'
    AND tablename = 'objects'
    AND policyname = 'data_exports_storage_read_current_authority'
    AND cmd = 'SELECT';

  IF v_policy IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: data-exports Storage SELECT policy is missing';
  END IF;
  IF position('can_export_business_data' in v_policy) = 0
     OR position('can_export_scoped_data' in v_policy) = 0
     OR position('data_exports' in v_policy) = 0
     OR position('auth.uid' in v_policy) = 0
     OR position('completed' in v_policy) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: Storage SELECT policy does not bind artifact reads to caller, export record, and current authority: %', v_policy;
  END IF;
  RAISE NOTICE 'ok: stored export Storage reads require a matching caller-owned record and current export authority';

  SELECT count(*) INTO v_n FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'data_exports'
    AND cmd = 'INSERT'
    AND COALESCE(with_check, '') LIKE '%can_export_business_data%'
    AND COALESCE(with_check, '') LIKE '%can_export_scoped_data%';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: data_exports INSERT policy must separately authorize full backups and scoped exports';
  END IF;
  RAISE NOTICE 'ok: data_exports INSERT policy retains owner/admin full backups and scoped entity authorization';
END
$g6$;

ROLLBACK;
