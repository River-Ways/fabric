-- Ensure the final migration ordering preserves the internal/no-JWT
-- writer branch while keeping browser writes membership-gated.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_oid oid := to_regprocedure('public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)');
  v_def text;
BEGIN
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'link_entities canonical signature is missing';
  END IF;

  SELECT pg_get_functiondef(v_oid) INTO v_def;
  IF v_def NOT ILIKE '%request.jwt.claims%' OR v_def NOT ILIKE '%get_current_staff%' THEN
    RAISE EXCEPTION 'link_entities no longer contains the dual-mode internal/browser authorization guard';
  END IF;
  IF v_def ILIKE '%assert_business_access%' THEN
    RAISE EXCEPTION 'generic tenant RPC closure overwrote the internal graph writer guard';
  END IF;
  IF has_function_privilege('anon', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute the internal graph writer';
  END IF;
  IF NOT has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated role lost the membership-guarded graph writer';
  END IF;
END;
$$;
