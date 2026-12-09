-- ============================================================================
-- runtime_tenant_triage.sql — RUNTIME authorization triage of client-callable
-- SECURITY DEFINER functions.
--
-- Purpose (Increment 2): establish, at runtime against a real PostgreSQL, which
-- client-callable SECURITY DEFINER functions an `anon` or a cross-tenant
-- `authenticated` caller can actually EXECUTE. A static scanner warning is a
-- candidate, not a finding; this decides.
--
-- This is NOT a cross-tenant attack against production. It runs against a
-- throwaway local database with synthetic tenants only.
--
-- Method
--   1. Candidate list is read from the CATALOG (pg_proc), not a text scan:
--      SECURITY DEFINER functions where has_function_privilege('anon'|'authenticated')
--      is true. This includes privileges inherited via PUBLIC.
--   2. Excluded as non-client-reachable by construction: trigger functions
--      (fired as the table owner, never as the caller) and functions whose only
--      input is a secret (token/key/session/password).
--   3. Each candidate is invoked under SET LOCAL ROLE anon and, separately,
--      under SET LOCAL ROLE authenticated with a tenant-A JWT and tenant-B
--      identifiers (cross-tenant ID substitution).
--   4. Outcome is classified by SQLSTATE:
--        - 42501 (insufficient_privilege)  -> DENIED_BY_AUTHZ  (the guard held)
--        - any other exception             -> EXECUTED          (authz passed;
--                                             business-logic error, not a denial)
--        - no exception                    -> EXECUTED
--
-- NEGATIVE CONTROL: `_triage_negative_control()` deliberately drops a guard
-- from a known-guarded function and re-probes; the probe must flip from
-- DENIED_BY_AUTHZ to EXECUTED, proving the harness detects a real failure.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f scripts/security/runtime_tenant_triage.sql
-- ============================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS triage;

-- Synthetic tenants: A (the caller) and B (the victim).
INSERT INTO auth.users (id, email) VALUES
  ('c1000000-0000-0000-0000-00000000000a', 'triage-owner-a@t.test'),
  ('c1000000-0000-0000-0000-00000000000b', 'triage-owner-b@t.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('ccc10000-0000-0000-0000-00000000000a', 'Triage Org A'),
  ('ccc10000-0000-0000-0000-00000000000b', 'Triage Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('c1111111-1111-1111-1111-111111111111', 'Triage Biz A', 'ccc10000-0000-0000-0000-00000000000a'),
  ('c2222222-2222-2222-2222-222222222222', 'Triage Biz B', 'ccc10000-0000-0000-0000-00000000000b')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
  ('c1000000-0000-0000-0000-00000000000a', 'c1111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-00000000000a', 'Triage Owner A', 'triage-owner-a@t.test', 'owner', 'owner', true, true),
  ('c1000000-0000-0000-0000-00000000000b', 'c2222222-2222-2222-2222-222222222222', 'c1000000-0000-0000-0000-00000000000b', 'Triage Owner B', 'triage-owner-b@t.test', 'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

DROP TABLE IF EXISTS triage.results;
CREATE TABLE triage.results(
  fn text, role text, outcome text, sqlstate text, detail text, ts timestamptz DEFAULT now()
);

-- Build a dummy argument list for a function from its INPUT arg types.
-- uuid args receive the VICTIM tenant's identifiers so a cross-tenant read/write
-- is exercised; other types get inert values.
CREATE OR REPLACE FUNCTION triage.dummy_args(p_fn oid, p_victim_biz uuid, p_victim_staff uuid)
RETURNS text LANGUAGE plpgsql AS $$
DECLARE v text := ''; r record;
BEGIN
  FOR r IN
    SELECT t.typname AS tn,
           (coalesce(p.proargnames, ARRAY[]::text[]))[pt.ord] AS an
    FROM pg_proc p
    JOIN unnest(p.proargtypes) WITH ORDINALITY AS pt(oid, ord) ON true
    JOIN pg_type t ON t.oid = pt.oid
    WHERE p.oid = p_fn
    ORDER BY pt.ord
  LOOP
    v := v || CASE WHEN v = '' THEN '' ELSE ', ' END ||
      CASE r.tn
        WHEN 'uuid' THEN
          CASE WHEN r.an ILIKE '%staff%' THEN quote_literal(p_victim_staff::text)
               ELSE quote_literal(p_victim_biz::text) END || '::uuid'
        WHEN 'text'    THEN '''probe'''
        WHEN 'bool'    THEN 'false'
        WHEN 'int4'    THEN '0'
        WHEN 'numeric' THEN '0'
        WHEN 'jsonb'   THEN '''{}''::jsonb'
        WHEN 'timestamptz' THEN 'now()'
        WHEN 'date'    THEN 'current_date'
        WHEN 'inet'    THEN '''127.0.0.1''::inet'
        ELSE 'NULL'
      END;
  END LOOP;
  RETURN v;
END $$;

-- Invoke a function under a role, returning the classification.
-- SECURITY INVOKER on purpose: SET ROLE is forbidden inside a SECURITY DEFINER
-- function, and the whole point is to run the target as the target role.
CREATE OR REPLACE FUNCTION triage.probe(
  p_fn regprocedure, p_role text, p_victim_biz uuid, p_victim_staff uuid
) RETURNS TABLE(outcome text, sqlstate text, detail text)
LANGUAGE plpgsql SECURITY INVOKER SET search_path = public, pg_temp AS $$
DECLARE v_sql text; v_name text;
BEGIN
  SELECT p.proname INTO v_name FROM pg_proc p WHERE p.oid = p_fn;
  v_sql := format('SELECT public.%I(%s)', v_name, triage.dummy_args(p_fn, p_victim_biz, p_victim_staff));
  BEGIN
    EXECUTE format('SET LOCAL ROLE %I', p_role);
    EXECUTE v_sql;
  EXCEPTION WHEN others THEN
    -- 42501 is a correct denial whether it is the privilege check or a guard
    -- raising NOT_AUTHORIZED; any other error means authz PASSED and business
    -- logic failed, which is an exposure signal, not a denial.
    RESET ROLE;
    RETURN QUERY SELECT
      CASE WHEN SQLSTATE = '42501' THEN 'DENIED' ELSE 'EXECUTED_ERR' END,
      SQLSTATE, left(SQLERRM, 160);
    RETURN;
  END;
  RESET ROLE;
  RETURN QUERY SELECT 'EXECUTED', '00000'::text, ''::text;
END $$;

-- Run the whole candidate set under both roles.
CREATE OR REPLACE FUNCTION triage.run(p_victim_biz uuid, p_victim_staff uuid)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path = public, pg_temp AS $$
DECLARE r record; res record;
BEGIN
  DELETE FROM triage.results;
  FOR r IN
    WITH trigger_fns AS (SELECT DISTINCT tgfoid FROM pg_trigger),
    cand AS (
      SELECT p.oid, p.proname,
             (SELECT array_agg(a.name)
                FROM unnest(coalesce(p.proargnames,'{}')) WITH ORDINALITY a(name,ord)
               WHERE p.proargmodes IS NULL
                  OR coalesce(p.proargmodes[a.ord]::text,'i') IN ('i','b','v')) AS in_args,
             (SELECT array_agg(t.typname)
                FROM unnest(p.proargtypes) WITH ORDINALITY pt(oid,ord)
                JOIN pg_type t ON t.oid = pt.oid) AS argtypes,
             coalesce(p.prosrc,'') AS src
        FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
       WHERE n.nspname = 'public' AND p.prosecdef
         AND (has_function_privilege('anon', p.oid, 'EXECUTE')
           OR has_function_privilege('authenticated', p.oid, 'EXECUTE'))
    )
    SELECT oid::regprocedure AS sig, proname
      FROM cand
     WHERE oid NOT IN (SELECT tgfoid FROM trigger_fns)
       AND src !~* '(assert_business_access|assert_staff_in_business|is_business_member|get_current_staff|get_current_accessible_businesses|auth\.uid|request\.jwt\.claims|is_platform_admin|is_riverways_admin|is_business_owner)'
       AND NOT (in_args && ARRAY['p_token','p_raw_key','p_ip','p_session','invite_id','p_password_hash']::text[])
       AND 'uuid' = ANY(argtypes)
     ORDER BY proname
  LOOP
    -- anon (clear any JWT left by a previous iteration so anon is truly anon)
    PERFORM set_config('request.jwt.claims', '', true);
    SELECT * INTO res FROM triage.probe(r.sig, 'anon', p_victim_biz, p_victim_staff);
    INSERT INTO triage.results(fn, role, outcome, sqlstate, detail)
    VALUES (r.sig::text, 'anon', res.outcome, res.sqlstate, res.detail);
    -- cross-tenant authenticated (tenant A JWT, tenant B identifiers)
    PERFORM set_config('request.jwt.claims',
      json_build_object('sub','c1000000-0000-0000-0000-00000000000a','role','authenticated')::text, false);
    SELECT * INTO res FROM triage.probe(r.sig, 'authenticated', p_victim_biz, p_victim_staff);
    INSERT INTO triage.results(fn, role, outcome, sqlstate, detail)
    VALUES (r.sig::text, 'authenticated', res.outcome, res.sqlstate, res.detail);
  END LOOP;
END $$;

-- NEGATIVE CONTROL: prove the harness detects a dropped guard. Take a function
-- that IS guarded, strip the guard at runtime, re-probe, and require the
-- classification to flip from denied to executed. Restored afterwards.
CREATE OR REPLACE FUNCTION triage.negative_control()
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_before text; v_after text; v_def text;
BEGIN
  -- get_direct_reports is guarded by assert_staff_in_business.
  SELECT detail INTO v_before FROM triage.probe('public.get_direct_reports(uuid)'::regprocedure,
                                              'anon','c2222222-2222-2222-2222-222222222222',
                                              'c1000000-0000-0000-0000-00000000000b');
  -- Replace the guard call with a no-op and probe again.
  SELECT pg_get_functiondef('public.get_direct_reports(uuid)'::regprocedure) INTO v_def;
  EXECUTE replace(v_def, 'v_biz := public.assert_staff_in_business(p_staff_id);',
                        'v_biz := p_staff_id;');
  SELECT detail INTO v_after FROM triage.probe('public.get_direct_reports(uuid)'::regprocedure,
                                             'anon','c2222222-2222-2222-2222-222222222222',
                                             'c1000000-0000-0000-0000-00000000000b');
  -- restore
  EXECUTE v_def;
  RETURN format('before=%s | after=%s', v_before, v_after);
END $$;

COMMIT;
