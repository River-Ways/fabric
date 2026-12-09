-- Regression contract for the public booking RPC. This is a catalog/source
-- check: it does not create customer records or execute a booking.
DO $$
DECLARE
  fn_oid OID := to_regprocedure(
    'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'
  );
  fn_definition TEXT;
  fn_is_definer BOOLEAN;
  fn_config TEXT[];
  public_can_execute BOOLEAN;
BEGIN
  IF fn_oid IS NULL THEN
    RAISE EXCEPTION 'FAIL: public booking RPC is missing';
  END IF;

  SELECT p.prosecdef, p.proconfig, pg_get_functiondef(p.oid)
    INTO fn_is_definer, fn_config, fn_definition
  FROM pg_proc p
  WHERE p.oid = fn_oid;

  IF fn_is_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'FAIL: booking RPC must remain SECURITY DEFINER for the restricted public write path';
  END IF;

  IF NOT has_function_privilege('anon', fn_oid, 'EXECUTE')
     OR NOT has_function_privilege('authenticated', fn_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: expected public booking roles cannot execute the RPC';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM aclexplode(COALESCE(
      (SELECT proacl FROM pg_proc WHERE oid = fn_oid),
      acldefault('f', (SELECT proowner FROM pg_proc WHERE oid = fn_oid))
    )) AS acl
    WHERE acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'
  ) INTO public_can_execute;

  IF public_can_execute THEN
    RAISE EXCEPTION 'FAIL: PUBLIC role must not receive blanket EXECUTE on the booking RPC';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM unnest(COALESCE(fn_config, ARRAY[]::TEXT[])) AS cfg
    WHERE cfg = 'search_path=public, extensions, auth, storage, pg_temp'
  ) THEN
    RAISE EXCEPTION 'FAIL: booking RPC search_path is not pinned';
  END IF;

  IF position('length(btrim(p_business_slug)) not between 1 and 120' in lower(fn_definition)) = 0
     OR position($needle$btrim(p_phone) !~ '^[+0-9() .-]*$needle$ in lower(fn_definition)) = 0
     OR position($needle$p_notes ~ '[[:cntrl:]]'$needle$ in lower(fn_definition)) = 0
     OR position('length(btrim(p_name)) not between 1 and 120' in lower(fn_definition)) = 0
     OR position('length(btrim(p_email)) not between 3 and 254' in lower(fn_definition)) = 0
     OR position('p_start_time <= now()' in lower(fn_definition)) = 0
     OR position('length(p_notes) > 1000' in lower(fn_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: booking RPC input bounds or future-time validation are missing';
  END IF;

  IF position('s.business_id = v_business_id' in lower(fn_definition)) = 0
     OR position('s.is_active is true' in lower(fn_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: booking RPC does not bind active services to the selected business';
  END IF;

  IF position('st.business_id = v_business_id' in lower(fn_definition)) = 0
     OR position('coalesce(st.is_active, true)' in lower(fn_definition)) = 0
     OR position('coalesce(st.active, true)' in lower(fn_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: booking RPC does not bind active staff to the selected business';
  END IF;

  IF position('on conflict (business_id, email) do nothing' in lower(fn_definition)) = 0
     OR position('select c.id into v_client_id' in lower(fn_definition)) = 0
     OR position('do update set name = excluded.name' in lower(fn_definition)) > 0
     OR position('phone = coalesce(excluded.phone' in lower(fn_definition)) > 0 THEN
    RAISE EXCEPTION 'FAIL: anonymous booking must not overwrite an existing CRM contact name or phone';
  END IF;

  IF position('pg_advisory_xact_lock' in lower(fn_definition)) = 0
     OR position('a.business_id = v_business_id' in lower(fn_definition)) = 0
     OR position('a.start_time < v_end' in lower(fn_definition)) = 0
     OR position('a.end_time > p_start_time' in lower(fn_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: booking RPC lost its per-business serialization or overlap guard';
  END IF;

  RAISE NOTICE 'PASS: public booking RPC has bounded inputs, business-scoped service/staff validation, overlap serialization, pinned search_path, and no PUBLIC execute grant';
END;
$$;
" in lower(fn_definition)) = 0
     OR position("p_notes ~ '[[:cntrl:]]'" in lower(fn_definition)) = 0
     OR IF position('length(btrim(p_name)) not between 1 and 120' in lower(fn_definition)) = 0
     OR position('length(btrim(p_email)) not between 3 and 254' in lower(fn_definition)) = 0
     OR position('p_start_time <= now()' in lower(fn_definition)) = 0
     OR position('length(p_notes) > 1000' in lower(fn_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: booking RPC input bounds or future-time validation are missing';
  END IF;

  IF position('s.business_id = v_business_id' in lower(fn_definition)) = 0
     OR position('s.is_active is true' in lower(fn_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: booking RPC does not bind active services to the selected business';
  END IF;

  IF position('st.business_id = v_business_id' in lower(fn_definition)) = 0
     OR position('coalesce(st.is_active, true)' in lower(fn_definition)) = 0
     OR position('coalesce(st.active, true)' in lower(fn_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: booking RPC does not bind active staff to the selected business';
  END IF;

  IF position('on conflict (business_id, email) do nothing' in lower(fn_definition)) = 0
     OR position('select c.id into v_client_id' in lower(fn_definition)) = 0
     OR position('do update set name = excluded.name' in lower(fn_definition)) > 0
     OR position('phone = coalesce(excluded.phone' in lower(fn_definition)) > 0 THEN
    RAISE EXCEPTION 'FAIL: anonymous booking must not overwrite an existing CRM contact name or phone';
  END IF;

  IF position('pg_advisory_xact_lock' in lower(fn_definition)) = 0
     OR position('a.business_id = v_business_id' in lower(fn_definition)) = 0
     OR position('a.start_time < v_end' in lower(fn_definition)) = 0
     OR position('a.end_time > p_start_time' in lower(fn_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: booking RPC lost its per-business serialization or overlap guard';
  END IF;

  RAISE NOTICE 'PASS: public booking RPC has bounded inputs, business-scoped service/staff validation, overlap serialization, pinned search_path, and no PUBLIC execute grant';
END;
$$;
