-- ============================================================================
-- Candidate rehearsal: can_access_module contract repair
-- ============================================================================
-- Rehearses supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_module_access_contract_repair.sql
-- against an isolated postgres. Proves the seven required properties:
--   1. documented return contract      5. deliberate dependency handling
--   2. tenant guard preserved          6. known/unknown/unavailable/unauthorized
--   3. ACLs incl. no PUBLIC EXECUTE    7. regression coverage (this file)
--   4. SECURITY DEFINER + search_path
--
-- Self-isolating: creates its own org/business/staff/entitlements fixtures so a
-- previous run's rows cannot make this pass. Every assertion is explicit.
--
-- Requires: 001, 002, 024, 028, 20260101000005, then the candidate.
-- ============================================================================
\set ON_ERROR_STOP on

-- Transaction-wrapped so the suite leaves NO residue: the fixtures and the
-- controlled catalog/readiness rows are rolled back, and the shared
-- module_plan_tiers/module_status state other suites may rely on is untouched.
-- A failure raises before ROLLBACK, the connection closes, and the implicit
-- rollback discards everything the same way.
BEGIN;

DO $suite$
DECLARE
  v_biz_a   UUID; v_biz_b   UUID; v_org UUID;
  v_user_a  UUID; v_user_b  UUID;
  v_anon    BOOLEAN;
  v_secdef  BOOLEAN;
  v_cfg     TEXT;
  v_ret     TEXT;
  v_cols    TEXT;
  r         RECORD;
  n         INT;
BEGIN
  RAISE NOTICE '==================================================';
  RAISE NOTICE 'CANDIDATE REHEARSAL: can_access_module repair';
  RAISE NOTICE '==================================================';

  -- ---------------------------------------------------------------- fixtures
  INSERT INTO public.organizations (name) VALUES ('rehearsal-org') RETURNING id INTO v_org;
  INSERT INTO public.businesses (name, organization_id) VALUES ('rehearsal-a', v_org) RETURNING id INTO v_biz_a;
  INSERT INTO public.businesses (name, organization_id) VALUES ('rehearsal-b', v_org) RETURNING id INTO v_biz_b;

  v_user_a := gen_random_uuid();
  v_user_b := gen_random_uuid();

  INSERT INTO public.staff (business_id, user_id, email, name, role, active)
    VALUES (v_biz_a, v_user_a, 'a@rehearsal.test', 'A', 'owner', true);
  INSERT INTO public.staff (business_id, user_id, email, name, role, active)
    VALUES (v_biz_b, v_user_b, 'b@rehearsal.test', 'B', 'owner', true);

  -- entitlements row with EMPTY features -- the live shape that produced the
  -- fail-open (COALESCE(features->>key, true) => everything granted).
  -- plan='team' => tier 2 (real mapping: free=0 starter=1 team=2 business=3 pro=4 scale=5), so crm/finance (tier 1) are entitled and
  -- sso (tier 3) is NOT -- which is what makes the not-entitled case testable.
  --
  -- Shape-tolerant by necessity: 028_business_entitlements.sql and 998 each
  -- declare this table with a different shape, and which one wins depends on
  -- the chain. 998's variant carries `feature TEXT NOT NULL`, so a fixture that
  -- only sets `features` fails the NOT NULL constraint in the full chain while
  -- passing against 028 alone. Detect and satisfy whichever shape is present
  -- rather than pinning one -- this suite tests can_access_module, not the
  -- entitlements table's history.
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema='public' AND table_name='business_entitlements'
       AND column_name='feature'
  ) THEN
    EXECUTE format(
      'INSERT INTO public.business_entitlements (business_id, features, plan, feature)
       VALUES (%L::uuid, %L::jsonb, %L, %L) ON CONFLICT DO NOTHING',
      v_biz_a, '{}', 'team', 'crm');
  ELSE
    INSERT INTO public.business_entitlements (business_id, features, plan)
      VALUES (v_biz_a, '{}'::jsonb, 'team')
      ON CONFLICT DO NOTHING;
  END IF;

  -- a controlled catalog + readiness state
  DELETE FROM public.module_status;
  DELETE FROM public.module_plan_tiers;
  INSERT INTO public.module_plan_tiers (module_key, min_plan_tier, display_name, category) VALUES
    ('crm',     1, 'CRM',     'sell'),
    ('finance', 1, 'Finance', 'money'),
    ('sso',     3, 'SSO',     'settings');
  INSERT INTO public.module_status (module_key, ready, notes) VALUES
    ('crm',     true,  'ready'),
    ('finance', false, 'NOT ready');

  -- ============================================================= 1. RETURN SHAPE
  SELECT pg_get_function_result(p.oid) INTO v_ret
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.proname='can_access_module';
  IF v_ret LIKE 'TABLE(%' THEN
    RAISE NOTICE 'PASS [1] return contract is TABLE(...): %', v_ret;
  ELSE
    RAISE EXCEPTION 'FAIL [1] return contract is % (expected TABLE)', v_ret;
  END IF;

  -- proargnames covers IN and OUT parameters; proargmodes marks OUT as 't'.
  -- Only the OUT names form the result row.
  SELECT string_agg(nm, ',' ORDER BY ord) INTO v_cols
    FROM (
      SELECT unnest(p.proargnames) AS nm,
             generate_subscripts(p.proargnames,1) AS ord,
             unnest(p.proargmodes) AS mode
        FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
       WHERE n.nspname='public' AND p.proname='can_access_module'
    ) s
   WHERE nm IS NOT NULL AND mode = 't';
  IF v_cols = 'can_access,entitled,ready,min_tier,current_tier' THEN
    RAISE NOTICE 'PASS [1] columns in order: %', v_cols;
  ELSE
    RAISE EXCEPTION 'FAIL [1] columns are % (expected can_access,entitled,ready,min_tier,current_tier)', v_cols;
  END IF;

  -- ======================================================== 2. PRIVILEGE SURFACE
  SELECT has_function_privilege('anon','public.can_access_module(uuid,text)','EXECUTE') INTO v_anon;
  IF NOT v_anon THEN
    RAISE NOTICE 'PASS [3] anon CANNOT execute can_access_module';
  ELSE
    RAISE EXCEPTION 'FAIL [3] anon CAN execute can_access_module (PUBLIC EXECUTE widening)';
  END IF;

  -- =============================================== 4. SECURITY DEFINER + search_path
  SELECT p.prosecdef, array_to_string(p.proconfig,',') INTO v_secdef, v_cfg
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.proname='can_access_module';
  IF v_secdef THEN RAISE NOTICE 'PASS [4] SECURITY DEFINER retained';
  ELSE RAISE EXCEPTION 'FAIL [4] SECURITY DEFINER lost'; END IF;
  IF v_cfg LIKE '%search_path=%' THEN RAISE NOTICE 'PASS [4] search_path pinned: %', v_cfg;
  ELSE RAISE EXCEPTION 'FAIL [4] search_path NOT pinned'; END IF;

  -- ================================================= 6. BEHAVIOUR AS MEMBER A
  -- PostgREST/JWT emulation: the ci_shim reads request.jwt.claims
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user_a::text)::text, true);

  -- 6a. known + ready + entitled => true
  SELECT * INTO r FROM public.can_access_module(v_biz_a, 'crm');
  IF r.can_access AND r.entitled AND r.ready THEN
    RAISE NOTICE 'PASS [6a] crm (ready+entitled) -> can_access=true (min_tier=% current_tier=%)', r.min_tier, r.current_tier;
  ELSE
    RAISE EXCEPTION 'FAIL [6a] crm -> %', row_to_json(r);
  END IF;

  -- 6b. known but NOT ready => false, ready=false (readiness gate restored)
  SELECT * INTO r FROM public.can_access_module(v_biz_a, 'finance');
  IF NOT r.can_access AND NOT r.ready AND r.entitled THEN
    RAISE NOTICE 'PASS [6b] finance (not ready) -> can_access=false, entitled=true, ready=false';
  ELSE
    RAISE EXCEPTION 'FAIL [6b] finance -> % (readiness gate NOT enforced)', row_to_json(r);
  END IF;

  -- 6c. UNKNOWN module => fail closed. THE central assertion.
  SELECT * INTO r FROM public.can_access_module(v_biz_a, 'zzz_not_a_module');
  IF NOT r.can_access AND NOT r.entitled AND NOT r.ready AND r.min_tier IS NULL THEN
    RAISE NOTICE 'PASS [6c] unknown module -> can_access=false (FAIL CLOSED, rule 5)';
  ELSE
    RAISE EXCEPTION 'FAIL [6c] unknown module -> % (FAIL-OPEN)', row_to_json(r);
  END IF;

  -- 6d. empty-string module key => fail closed
  SELECT * INTO r FROM public.can_access_module(v_biz_a, '');
  IF NOT r.can_access THEN
    RAISE NOTICE 'PASS [6d] empty module key -> can_access=false';
  ELSE
    RAISE EXCEPTION 'FAIL [6d] empty module key -> % (FAIL-OPEN)', row_to_json(r);
  END IF;

  -- 6e. NOT entitled (tier 3 module, this business is tier <3) => false, entitled=false
  SELECT * INTO r FROM public.can_access_module(v_biz_a, 'sso');
  IF NOT r.can_access AND NOT r.entitled THEN
    RAISE NOTICE 'PASS [6e] sso (tier % > current %) -> can_access=false, entitled=false', r.min_tier, r.current_tier;
  ELSE
    RAISE EXCEPTION 'FAIL [6e] sso -> %', row_to_json(r);
  END IF;

  -- ==================================================== 2. TENANT ISOLATION
  -- Business A's member must not read business B's entitlement state.
  -- assert_business_access raises SQLSTATE 42501 with 'Not authorized' or
  -- 'NOT_AUTHORIZED' depending on which definition is in force, so match the
  -- SQLSTATE and accept either message rather than pinning the wording.
  BEGIN
    SELECT * INTO r FROM public.can_access_module(v_biz_b, 'crm');
    RAISE EXCEPTION 'FAIL [2] cross-tenant call SUCCEEDED for business B as member of A';
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'PASS [2] cross-tenant denied (42501): %', SQLERRM;
    WHEN raise_exception THEN
      IF SQLERRM LIKE '%AUTHORIZED%' OR SQLERRM LIKE '%authorized%'
         OR SQLERRM LIKE '%Authentication required%' THEN
        RAISE NOTICE 'PASS [2] cross-tenant denied: %', SQLERRM;
      ELSE
        RAISE EXCEPTION 'FAIL [2] cross-tenant raised unexpected: %', SQLERRM;
      END IF;
  END;

  -- ================================================ list_accessible_modules shape
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user_a::text)::text, true);
  SELECT count(*) INTO n FROM public.list_accessible_modules(v_biz_a);
  IF n = 3 THEN
    RAISE NOTICE 'PASS [3b] list_accessible_modules returns catalog rows: %', n;
  ELSE
    RAISE EXCEPTION 'FAIL [3b] list_accessible_modules returned % rows (expected 3)', n;
  END IF;

  -- The client filters on can_access; the column MUST exist and be accurate.
  SELECT count(*) INTO n FROM public.list_accessible_modules(v_biz_a) WHERE can_access;
  IF n = 1 THEN
    RAISE NOTICE 'PASS [3b] exactly 1 accessible (crm only; finance not ready, sso not entitled)';
  ELSE
    RAISE EXCEPTION 'FAIL [3b] % accessible modules (expected 1)', n;
  END IF;

  -- ============================================== 6f. non-member => no leak
  PERFORM set_config('request.jwt.claims', json_build_object('sub', gen_random_uuid()::text)::text, true);
  BEGIN
    SELECT * INTO r FROM public.can_access_module(v_biz_a, 'crm');
    RAISE EXCEPTION 'FAIL [6f] non-member call SUCCEEDED';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    RAISE NOTICE 'PASS [6f] non-member denied: %', SQLERRM;
  END;

  -- ============================================== 7. anon role is denied at the ACL
  PERFORM set_config('request.jwt.claims', '', true);
  SET LOCAL ROLE anon;
  BEGIN
    PERFORM public.can_access_module(v_biz_a, 'crm');
    RESET ROLE;
    RAISE EXCEPTION 'FAIL [7] anon executed can_access_module';
  EXCEPTION WHEN insufficient_privilege THEN
    RESET ROLE;
    RAISE NOTICE 'PASS [7] anon denied at the ACL: %', SQLERRM;
  END;
  RESET ROLE;

  RAISE NOTICE '==================================================';
  RAISE NOTICE 'ALL CANDIDATE REHEARSAL ASSERTIONS PASSED';
  RAISE NOTICE '==================================================';
END;
$suite$;

-- Explicit ROLLBACK: fixtures and catalog overrides are discarded, so the suite
-- is safe to run against a shared database and leaves no residue for later
-- suites (e.g. anything asserting the real module_plan_tiers seed).
ROLLBACK;
