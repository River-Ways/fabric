-- Time-off request self-service and approval authorization regression.
DO $verify$
DECLARE
  v_count integer;
  v_bad text;
  v_name text;
  v_signature text;
  v_definition text;
  v_config text[];
  v_public_execute boolean;
BEGIN
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.time_off_requests'::regclass) THEN
    RAISE EXCEPTION 'FAIL: RLS disabled on time_off_requests';
  END IF;
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_off_requests'
    AND policyname IN ('time_off_requests_self_select', 'time_off_requests_management_select');
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'FAIL: expected two time-off read policies, found %', v_count;
  END IF;
  SELECT string_agg(policyname || ' (' || cmd || ')', ', ') INTO v_bad
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_off_requests' AND cmd = 'ALL';
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: broad time-off policy remains: %', v_bad;
  END IF;

  IF has_table_privilege('anon', 'public.time_off_requests', 'SELECT')
     OR has_table_privilege('anon', 'public.time_off_requests', 'INSERT')
     OR has_table_privilege('anon', 'public.time_off_requests', 'UPDATE')
     OR has_table_privilege('anon', 'public.time_off_requests', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: anon retains time-off table privileges';
  END IF;
  IF has_table_privilege('authenticated', 'public.time_off_requests', 'INSERT')
     OR has_table_privilege('authenticated', 'public.time_off_requests', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.time_off_requests', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: browser clients retain direct time-off mutations';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.time_off_requests', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost time-off request reads';
  END IF;

  FOR v_name, v_signature IN
    SELECT * FROM (VALUES
      ('request_time_off', 'public.request_time_off(text,date,date,text)'),
      ('approve_time_off', 'public.approve_time_off(uuid)'),
      ('deny_time_off', 'public.deny_time_off(uuid,text)')
    ) AS f(name, signature)
  LOOP
    IF has_function_privilege('anon', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: anon can execute %', v_name;
    END IF;
    IF NOT has_function_privilege('authenticated', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: authenticated lost %', v_name;
    END IF;
    SELECT EXISTS (
      SELECT 1 FROM pg_proc p, LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
      WHERE p.oid = v_signature::regprocedure
        AND a.grantee = 0 AND a.privilege_type = 'EXECUTE'
    ) INTO v_public_execute;
    IF v_public_execute THEN
      RAISE EXCEPTION 'FAIL: PUBLIC can execute %', v_name;
    END IF;
    SELECT pg_get_functiondef(p.oid), p.proconfig
    INTO v_definition, v_config
    FROM pg_proc p WHERE p.oid = v_signature::regprocedure;
    IF position('auth.uid()' IN v_definition) = 0
       OR NOT (COALESCE(v_config, '{}'::text[]) @> ARRAY['search_path=public']) THEN
      RAISE EXCEPTION 'FAIL: % lacks caller guard or pinned search_path', v_name;
    END IF;
  END LOOP;

  IF position('v_request.staff_id = v_staff.id' IN pg_get_functiondef('public.approve_time_off(uuid)'::regprocedure)) = 0
     OR position('v_request.staff_id = v_staff.id' IN pg_get_functiondef('public.deny_time_off(uuid,text)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'FAIL: time-off self-approval protection missing';
  END IF;

  RAISE NOTICE 'PASS: time-off reads are scoped and all writes use guarded authenticated RPCs';
END
$verify$;
