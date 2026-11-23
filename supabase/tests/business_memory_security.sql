-- Static privilege and schema invariants for the business-memory migration.
-- Run after applying the migration to a disposable PostgreSQL 17/Supabase database.
DO $test$
DECLARE
  v_rls BOOLEAN;
  v_force_rls BOOLEAN;
  v_search_invoker BOOLEAN;
  v_rate_limit_definer BOOLEAN;
BEGIN
  SELECT c.relrowsecurity, c.relforcerowsecurity
    INTO v_rls, v_force_rls
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relname = 'business_knowledge_chunks';

  IF v_rls IS DISTINCT FROM TRUE OR v_force_rls IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'business_knowledge_chunks must have RLS enabled and forced';
  END IF;

  IF has_table_privilege('anon', 'public.business_knowledge_chunks', 'SELECT') THEN
    RAISE EXCEPTION 'anon must not read business-memory chunks';
  END IF;

  IF has_table_privilege('authenticated', 'public.business_knowledge_chunks', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated must receive only explicit column-level SELECT';
  END IF;

  IF has_column_privilege('authenticated', 'public.business_knowledge_chunks', 'created_by', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated must not be able to read business-memory creator IDs';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'business_knowledge_chunks'
      AND policyname = 'business_knowledge_chunks_select_tenant'
      AND cmd = 'SELECT'
      AND qual ILIKE '%get_current_staff%'
  ) THEN
    RAISE EXCEPTION 'business-memory SELECT policy must scope rows through get_current_staff()';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.business_knowledge_chunks', 'content', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated must retain tenant-RLS-scoped content SELECT';
  END IF;

  IF has_schema_privilege('authenticated', 'avenize_private', 'USAGE') THEN
    RAISE EXCEPTION 'authenticated must not have access to the private rate-limit schema';
  END IF;

  IF has_function_privilege('anon',
    'public.search_business_knowledge_chunks(uuid,extensions.vector,double precision,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute business-memory search';
  END IF;

  IF NOT has_function_privilege('authenticated',
    'public.search_business_knowledge_chunks(uuid,extensions.vector,double precision,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must execute business-memory search under RLS';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.business_knowledge_chunks', 'search_document', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated must read the generated search_document through the invoker fallback';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public'
      AND indexname = 'business_knowledge_chunks_search_document_gin_idx'
  ) THEN
    RAISE EXCEPTION 'business-memory full-text GIN index is missing';
  END IF;

  IF has_function_privilege('anon',
    'public.search_business_knowledge_chunks_text(uuid,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute business-memory full-text search';
  END IF;

  IF NOT has_function_privilege('authenticated',
    'public.search_business_knowledge_chunks_text(uuid,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must execute business-memory full-text search under RLS';
  END IF;

  IF (SELECT prosecdef FROM pg_proc WHERE oid =
    'public.search_business_knowledge_chunks_text(uuid,text,integer)'::regprocedure) IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'business-memory full-text RPC must remain SECURITY INVOKER';
  END IF;

  IF has_function_privilege('authenticated',
    'public.consume_business_memory_rate_limit(uuid,text,integer,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must not call the service-only rate-limit function';
  END IF;

  IF NOT has_function_privilege('service_role',
    'public.consume_business_memory_rate_limit(uuid,text,integer,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must be able to consume rate-limit slots';
  END IF;

  SELECT p.prosecdef INTO v_search_invoker
  FROM pg_proc p
  WHERE p.oid = 'public.search_business_knowledge_chunks(uuid,extensions.vector,double precision,integer)'::regprocedure;

  IF v_search_invoker IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'business-memory search RPC must remain SECURITY INVOKER';
  END IF;

  SELECT p.prosecdef INTO v_rate_limit_definer
  FROM pg_proc p
  WHERE p.oid = 'public.consume_business_memory_rate_limit(uuid,text,integer,integer)'::regprocedure;

  IF v_rate_limit_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'rate-limit RPC must be SECURITY DEFINER to isolate its private table';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.consume_business_memory_rate_limit(uuid,text,integer,integer)'::regprocedure
      AND array_to_string(proconfig, ',') LIKE '%search_path=pg_catalog, avenize_private, pg_temp%'
  ) THEN
    RAISE EXCEPTION 'rate-limit SECURITY DEFINER RPC must pin pg_catalog/private schema and place pg_temp last';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND indexname = 'business_knowledge_chunks_embedding_hnsw_idx'
  ) THEN
    RAISE EXCEPTION 'business-memory HNSW index is missing';
  END IF;
END
$test$;
