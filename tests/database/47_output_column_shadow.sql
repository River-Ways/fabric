-- =============================================================================
-- 42702 output-column shadow -- class regression gate
-- =============================================================================
-- A function declared `RETURNS TABLE(id uuid, ...)` makes `id` a PL/pgSQL
-- variable. An unqualified reference to that name cannot be resolved against a
-- table column and raises
--
--   42702 column reference "id" is ambiguous
--
-- AT PLAN TIME, so EVERY call fails, and because the failure is one invocation
-- the whole statement rolls back. This is what killed submit_timesheet (the
-- totals recompute, the approvals row and the status change all rolled back
-- together) and eight further functions:
--
--   get_full_team                     staff_id
--   get_time_entries_range            id
--   intelligence_capacity             open_tasks / open_tickets
--   intelligence_process_bottlenecks  id, age_days, task_age
--   intelligence_risk_anomalies       amount
--   record_outcome                    id
--   record_recommendation_outcome     id
--   said_vs_used                      module_key
--
-- MEASURED: 9 of 108 RETURNS TABLE functions were dead.
--
-- WHY THIS IS DYNAMIC AND NOT A STATIC SCAN
-- A static scan over prosrc produced 65 candidates here and almost all were
-- false positives -- `id` is often a plain parameter name, or the reference is
-- qualified elsewhere in the same body. Only executing the function settles it.
-- This suite therefore CALLS every RETURNS TABLE function with NULL cast to its
-- DECLARED argument types and fails on the 42702 signature alone.
--
-- The argument cast is load-bearing. A first draft passed
-- `nullif(repeat('x',1),null)` -- which is the text 'x', not NULL -- so every
-- candidate failed argument resolution with 42883 and the probe reported a
-- vacuous "0 findings". Assertion 4 below is the permanent guard against that:
-- it installs a KNOWN shadowed function and requires the probe to catch it, so
-- a probe that cannot detect the defect fails the suite instead of passing it.
-- =============================================================================
\set ON_ERROR_STOP on

DROP FUNCTION IF EXISTS public.__shadow_probe_canary(uuid);
DROP FUNCTION IF EXISTS public.__shadow_probe_executes(text,text);

-- Executes a function and reports whether it actually RAN. A domain error
-- (insufficient_privilege, no_data_found, or any application RAISE) means the
-- body executed and then rejected the fixture -- that is a PASS here.
-- A structural failure (42804 result-type mismatch, 42702, 42883) means the
-- function is still broken. This is the distinction assertion 1 cannot make.
CREATE OR REPLACE FUNCTION public.__shadow_probe_executes(p_fn text, p_args text)
RETURNS boolean
LANGUAGE plpgsql
AS $probe$
BEGIN
  BEGIN
    EXECUTE format('SELECT * FROM public.%I(%s)', p_fn, p_args);
  EXCEPTION
    WHEN ambiguous_column OR datatype_mismatch OR undefined_function THEN
      RETURN FALSE;                      -- still structurally broken
    WHEN OTHERS THEN
      RETURN TRUE;                       -- ran, then rejected the fixture
  END;
  RETURN TRUE;
END;
$probe$;

-- The canary: deliberately shadowed, used only by assertion 4.
CREATE FUNCTION public.__shadow_probe_canary(p_x uuid)
RETURNS TABLE(id uuid, note text)
LANGUAGE plpgsql AS $canary$
BEGIN
  -- `id` here is ambiguous: the OUT column vs public.tasks.id.
  RETURN QUERY SELECT t.id, 'x'::text FROM tasks t WHERE id = p_x;
END;
$canary$;

DO $suite$
DECLARE
  r RECORD;
  argtypes TEXT[];
  call_args TEXT;
  bad TEXT[] := ARRAY[]::TEXT[];
  n INT := 0;
  canary_caught BOOLEAN := FALSE;
  probe_biz UUID;
  v_failures TEXT[] := ARRAY[]::TEXT[];
  fn TEXT;
BEGIN
  -- ---------------------------------------------------------------------------
  -- 1-2. Every RETURNS TABLE function in public must be callable
  -- ---------------------------------------------------------------------------
  FOR r IN
    SELECT p.oid, p.proname, pg_get_function_identity_arguments(p.oid) AS idargs
    FROM pg_proc p
    JOIN pg_namespace nsp ON nsp.oid = p.pronamespace
    WHERE nsp.nspname = 'public'
      AND p.prokind = 'f'
      AND p.prorettype = 'record'::regtype
      AND p.proname NOT LIKE '\_\_shadow\_probe\_%'
    ORDER BY p.proname
  LOOP
    n := n + 1;

    SELECT array_agg(ltrim(regexp_replace(trim(elem), '^.*\s', '')))
      INTO argtypes
    FROM unnest(string_to_array(r.idargs, ',')) AS elem
    WHERE trim(elem) <> '';

    IF argtypes IS NULL THEN
      call_args := '';
    ELSE
      SELECT string_agg('NULL::' || t, ', ') INTO call_args FROM unnest(argtypes) AS t;
    END IF;

    BEGIN
      EXECUTE format('SELECT * FROM public.%I(%s)', r.proname, call_args);
    EXCEPTION
      WHEN ambiguous_column THEN
        bad := array_append(bad, r.proname);
      WHEN OTHERS THEN
        -- NOT the shadow defect. The call reached the planner, so the body
        -- resolved -- it either ran or rejected the NULL arguments. That is
        -- exactly the distinction that matters here.
        NULL;
    END;
  END LOOP;

  IF array_length(bad, 1) IS NOT NULL THEN
    v_failures := array_append(v_failures,
      format('1. %s RETURNS TABLE function(s) still raise 42702: %s',
             array_length(bad, 1), array_to_string(bad, ', ')));
  END IF;

  IF n < 90 THEN
    v_failures := array_append(v_failures,
      format('2. probe only reached %s functions -- it is not scanning the schema', n));
  END IF;

  -- ---------------------------------------------------------------------------
  -- 3. The repaired functions must actually EXECUTE, not merely resolve names
  -- ---------------------------------------------------------------------------
  -- Assertion 1 only proves the planner got past name resolution. It cannot
  -- see a 42804 "structure of query does not match function result type", and
  -- neither can a static scan. That is how the first version of this repair
  -- shipped `intelligence_capacity` with COUNT() (bigint) feeding an INTEGER
  -- output column: assertion 1 was green and the function still failed on every
  -- call. These probes distinguish "ran" from "broke".
  --
  -- A domain error (e.g. 'Claim not found') means the body EXECUTED and then
  -- rejected the fixture, which is the pass condition here.
  IF NOT public.__shadow_probe_executes('get_time_entries_range',
        format('CURRENT_DATE - 7, CURRENT_DATE')) THEN
    v_failures := array_append(v_failures, '3. get_time_entries_range does not execute');
  END IF;
  IF NOT public.__shadow_probe_executes('get_full_team',
        format('%L::uuid', '00000000-0000-0000-0000-0000000000ff')) THEN
    v_failures := array_append(v_failures, '3b. get_full_team does not execute');
  END IF;

  -- The four that return per-business rows are exercised against a real
  -- business id when one exists, so the query plans and the result type is
  -- checked against actual data.
  SELECT b.id INTO probe_biz FROM businesses b LIMIT 1;
  IF probe_biz IS NOT NULL THEN
    FOREACH fn IN ARRAY ARRAY[
      'intelligence_capacity', 'intelligence_process_bottlenecks',
      'intelligence_risk_anomalies', 'said_vs_used'
    ] LOOP
      IF NOT public.__shadow_probe_executes(fn, format('%L::uuid', probe_biz)) THEN
        v_failures := array_append(v_failures,
          format('3c. %s does not execute (result type or body failure)', fn));
      END IF;
    END LOOP;
  END IF;

  -- record_outcome / record_recommendation_outcome legitimately raise
  -- 'Claim not found' for a missing id; that is the pass condition.
  IF NOT public.__shadow_probe_executes('record_outcome',
        format('%L::uuid, ''{}''::jsonb', '00000000-0000-0000-0000-0000000000ff')) THEN
    v_failures := array_append(v_failures, '3d. record_outcome does not execute');
  END IF;
  IF NOT public.__shadow_probe_executes('record_recommendation_outcome',
        format('%L::uuid, ''{}''::jsonb', '00000000-0000-0000-0000-0000000000ff')) THEN
    v_failures := array_append(v_failures, '3e. record_recommendation_outcome does not execute');
  END IF;

  -- ---------------------------------------------------------------------------
  -- 4. NEGATIVE CONTROL -- the probe must catch a known shadowed function
  -- ---------------------------------------------------------------------------
  BEGIN
    EXECUTE 'SELECT * FROM public.__shadow_probe_canary(NULL::uuid)';
  EXCEPTION
    WHEN ambiguous_column THEN
      canary_caught := TRUE;
    WHEN OTHERS THEN
      NULL;
  END;
  IF NOT canary_caught THEN
    v_failures := array_append(v_failures,
      '4. PROBE IS BLIND: it did not detect the deliberately shadowed canary, so assertion 1 proves nothing');
  END IF;

  -- ---------------------------------------------------------------------------
  -- 5. anon must not reach the repaired readers
  -- ---------------------------------------------------------------------------
  FOREACH fn IN ARRAY ARRAY[
    'get_full_team(uuid)',
    'get_time_entries_range(date,date)',
    'intelligence_capacity(uuid)',
    'intelligence_process_bottlenecks(uuid)',
    'intelligence_risk_anomalies(uuid)',
    'said_vs_used(uuid)'
  ] LOOP
    IF has_function_privilege('anon', 'public.' || fn, 'EXECUTE') THEN
      v_failures := array_append(v_failures, format('5. anon still holds EXECUTE on %s', fn));
    END IF;
  END LOOP;

  -- ---------------------------------------------------------------------------
  -- Report
  -- ---------------------------------------------------------------------------
  IF array_length(v_failures, 1) IS NULL THEN
    RAISE NOTICE 'output_column_shadow: ALL CHECKS PASSED (% RETURNS TABLE functions probed, 0 shadowed)', n;
  ELSE
    RAISE NOTICE 'output_column_shadow: % FAILURE(S)', array_length(v_failures, 1);
    FOR fn IN SELECT unnest(v_failures) LOOP
      RAISE NOTICE '  FAIL: %', fn;
    END LOOP;
    RAISE EXCEPTION 'output column shadow suite FAILED';
  END IF;
END
$suite$;

DROP FUNCTION IF EXISTS public.__shadow_probe_canary(uuid);

DROP FUNCTION IF EXISTS public.__shadow_probe_canary(uuid);
DROP FUNCTION IF EXISTS public.__shadow_probe_executes(text,text);
