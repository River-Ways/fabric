-- ============================================================================
-- Support Command Centre - tenant isolation matrix
-- ============================================================================
-- Proves, against the real database, that a member of business B cannot use
-- ANY public support RPC on business A's case, config or suggestions.
--
-- Positive controls run first as business A's owner, so a function that simply
-- raises for everyone cannot make the negative matrix pass. The grant matrix at
-- the end proves the effective privileges after the whole chain (including the
-- 998 blanket grant) are: public API = authenticated + service_role, internal
-- helpers = service_role only, anon/PUBLIC = none.
--
-- Re-runnable: every run creates fresh random organisations/businesses.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/66_support_tenant_isolation_matrix.sql
-- ============================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_eq(
  p_query text, p_expected text[], p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_actual text[];
BEGIN
  EXECUTE format('SELECT array_agg((x)::text) FROM (%s) AS q(x)', p_query)
    INTO v_actual;
  IF COALESCE(v_actual, ARRAY[]::text[]) IS DISTINCT FROM COALESCE(p_expected, ARRAY[]::text[]) THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, v_actual;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_raises(
  p_stmt text, p_sqlstate text, p_description text
) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN others THEN
    IF SQLSTATE <> p_sqlstate THEN
      RAISE EXCEPTION 'TEST FAIL: % -- expected SQLSTATE %, got % (%)',
        p_description, p_sqlstate, SQLSTATE, SQLERRM;
    END IF;
    RAISE NOTICE 'ok (raised %): %', p_sqlstate, p_description;
    RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement did not raise', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
DECLARE
  v_org_a uuid := gen_random_uuid();
  v_org_b uuid := gen_random_uuid();
  v_biz_a uuid := gen_random_uuid();
  v_biz_b uuid := gen_random_uuid();
  v_owner_a uuid := gen_random_uuid();
  v_staff_a uuid := gen_random_uuid();
  v_owner_b uuid := gen_random_uuid();
  v_staff_row_a uuid := gen_random_uuid();
  v_staff_row_b uuid := gen_random_uuid();
  v_contact_a uuid := gen_random_uuid();
  v_deal_a uuid := gen_random_uuid();
  v_deal_b uuid := gen_random_uuid();
BEGIN
  INSERT INTO organizations (id, name) VALUES
    (v_org_a, 'Matrix Org A ' || v_org_a),
    (v_org_b, 'Matrix Org B ' || v_org_b);

  INSERT INTO businesses (id, name, organization_id, base_currency)
  VALUES
    (v_biz_a, 'Matrix Business A', v_org_a, 'NGN'),
    (v_biz_b, 'Matrix Business B', v_org_b, 'NGN');

  INSERT INTO auth.users (id, email) VALUES
    (v_owner_a, 'matrix-owner-a-' || v_owner_a || '@example.com'),
    (v_staff_a, 'matrix-staff-a-' || v_staff_a || '@example.com'),
    (v_owner_b, 'matrix-owner-b-' || v_owner_b || '@example.com');

  INSERT INTO staff (id, business_id, user_id, name, full_name, email, role, active)
  VALUES
    (v_staff_row_a, v_biz_a, v_owner_a, 'Owner A', 'Owner A', 'matrix-owner-a@example.com', 'owner', true),
    (gen_random_uuid(), v_biz_a, v_staff_a, 'Staff A', 'Staff A', 'matrix-staff-a@example.com', 'staff', true),
    (v_staff_row_b, v_biz_b, v_owner_b, 'Owner B', 'Owner B', 'matrix-owner-b@example.com', 'owner', true);

  INSERT INTO contacts (id, business_id, name, email)
  VALUES (v_contact_a, v_biz_a, 'Ada Matrix', 'ada.matrix@example.com');

  INSERT INTO deals (id, business_id, title) VALUES
    (v_deal_a, v_biz_a, 'Deal A'),
    (v_deal_b, v_biz_b, 'Deal B');

  PERFORM set_config('tests.biz_a', v_biz_a::text, false);
  PERFORM set_config('tests.biz_b', v_biz_b::text, false);
  PERFORM set_config('tests.owner_a', v_owner_a::text, false);
  PERFORM set_config('tests.staff_a', v_staff_a::text, false);
  PERFORM set_config('tests.owner_b', v_owner_b::text, false);
  PERFORM set_config('tests.staff_row_a', v_staff_row_a::text, false);
  PERFORM set_config('tests.staff_row_b', v_staff_row_b::text, false);
  PERFORM set_config('tests.contact_a', v_contact_a::text, false);
  PERFORM set_config('tests.deal_a', v_deal_a::text, false);
  PERFORM set_config('tests.deal_b', v_deal_b::text, false);
END
$fixture$;

-- ---------------------------------------------------------------------------
-- SETUP + POSITIVE CONTROLS (business A owner)
-- ---------------------------------------------------------------------------
DO $setup$
DECLARE
  v_biz uuid := current_setting('tests.biz_a')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
  v_contact uuid := current_setting('tests.contact_a')::uuid;
  v_deal_a uuid := current_setting('tests.deal_a')::uuid;
  v_staff_row uuid := current_setting('tests.staff_row_a')::uuid;
  v_case jsonb;
  v_case_id uuid;
  v_sg jsonb;
  v_sg_a uuid;
  v_sg_b uuid;
BEGIN
  PERFORM tests.set_user(v_owner);

  v_case := support_case_create(
    v_biz, 'Tenant matrix case', 'Cross-tenant matrix fixture.',
    'high', 'in_app', v_contact, NULL, NULL, NULL, 'billing');
  v_case_id := (v_case ->> 'id')::uuid;
  PERFORM set_config('tests.case_a', v_case_id::text, false);

  PERFORM tests.assert_raises(
    format($q$ SELECT support_case_create(%L, 'Bad source', 'x', 'medium', 'whatsapp') $q$, v_biz),
    '22023', 'unsupported source is rejected before the live CHECK');

  v_sg := support_ai_suggest(v_case_id);
  v_sg_a := (v_sg -> 0 ->> 'id')::uuid;
  v_sg_b := (v_sg -> 1 ->> 'id')::uuid;
  PERFORM set_config('tests.suggestion_a', v_sg_a::text, false);
  PERFORM set_config('tests.suggestion_b', v_sg_b::text, false);

  PERFORM tests.assert_eq(
    format($q$ SELECT (jsonb_array_length(support_case_board(%L) -> 'cases') >= 1)::text $q$, v_biz),
    ARRAY['true'], 'positive: owner reads the board');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_detail(%L) -> 'case' ->> 'id') $q$, v_case_id),
    ARRAY[v_case_id::text], 'positive: owner reads the case');
  PERFORM tests.assert_eq(
    format($q$ SELECT (jsonb_array_length(support_case_journey(%L) -> 'steps') >= 4)::text $q$, v_case_id),
    ARRAY['true'], 'positive: owner reads the journey');
  PERFORM tests.assert_eq(
    format($q$ SELECT (jsonb_array_length(support_case_config(%L) -> 'statuses') >= 5)::text $q$, v_biz),
    ARRAY['true'], 'positive: owner reads the taxonomy');
  PERFORM tests.assert_eq(
    format($q$ SELECT ((support_insights(%L) -> 'totals' ->> 'total')::int >= 1)::text $q$, v_biz),
    ARRAY['true'], 'positive: owner reads insights');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_update(%L, %L) ->> 'subject') $q$, v_case_id, 'Updated by owner'),
    ARRAY['Updated by owner'], 'positive: owner updates the case');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_link(%L, 'deal', %L) ->> 'ok') $q$, v_case_id, v_deal_a),
    ARRAY['true'], 'positive: owner links a same-business deal');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_assign(%L, %L) ->> 'ok') $q$, v_case_id, v_staff_row),
    ARRAY['true'], 'positive: owner assigns a same-business member');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_create_task(%L, %L) ->> 'ok') $q$, v_case_id, 'Matrix task'),
    ARRAY['true'], 'positive: owner creates a follow-up task');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_advance_stage(%L, 'triage', false) ->> 'ok') $q$, v_case_id),
    ARRAY['true'], 'positive: owner completes the active stage');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_escalate(%L, %L) ->> 'ok') $q$, v_case_id, 'Matrix escalation'),
    ARRAY['true'], 'positive: owner escalates');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_apply_suggestion(%L) ->> 'ok') $q$, v_sg_a),
    ARRAY['true'], 'positive: owner applies a proposal');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_dismiss_suggestion(%L) ->> 'ok') $q$, v_sg_b),
    ARRAY['true'], 'positive: owner dismisses a proposal');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_upsert_status(%L, 'matrix_status', 'Matrix status', 90, 'open', false, false) ->> 'ok') $q$, v_biz),
    ARRAY['true'], 'positive: owner adds a status');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_delete_status(%L, 'matrix_status') ->> 'ok') $q$, v_biz),
    ARRAY['true'], 'positive: owner deletes an unused custom status');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_upsert_priority(%L, 'matrix_priority', 'Matrix priority', 5, false) ->> 'ok') $q$, v_biz),
    ARRAY['true'], 'positive: owner adds a priority');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_upsert_sla_policy(%L, 'Matrix SLA', 'medium', 60, 240, false) ->> 'ok') $q$, v_biz),
    ARRAY['true'], 'positive: owner adds an SLA policy');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_upsert_journey_stage(%L, 'matrix_stage', 'Matrix stage', 90, 'staff', false, false) ->> 'ok') $q$, v_biz),
    ARRAY['true'], 'positive: owner adds a journey stage');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_transition(%L, 'in_progress') ->> 'ok') $q$, v_case_id),
    ARRAY['true'], 'positive: owner moves the case');

  PERFORM tests.assert_raises(
    format($q$ SELECT support_case_link(%L, 'deal', %L) $q$, v_case_id, current_setting('tests.deal_b')::uuid),
    '42501', 'positive control: a same-tenant member cannot link another tenant deal');
END
$setup$;

-- ---------------------------------------------------------------------------
-- NEGATIVE MATRIX (business B owner against every public RPC)
-- ---------------------------------------------------------------------------
DO $matrix$
DECLARE
  v_biz_a uuid := current_setting('tests.biz_a')::uuid;
  v_case_a uuid := current_setting('tests.case_a')::uuid;
  v_owner_b uuid := current_setting('tests.owner_b')::uuid;
  v_staff_row_a uuid := current_setting('tests.staff_row_a')::uuid;
  v_deal_b uuid := current_setting('tests.deal_b')::uuid;
  v_sg_a uuid := current_setting('tests.suggestion_a')::uuid;
  v_sg_b uuid := current_setting('tests.suggestion_b')::uuid;
BEGIN
  PERFORM tests.set_user(v_owner_b);

  PERFORM tests.assert_raises(
    format('SELECT support_case_create(%L, %L, %L)', v_biz_a, 'Hijack', 'x'),
    '42501', 'cross-tenant: support_case_create');
  PERFORM tests.assert_raises(
    format('SELECT support_case_update(%L, %L)', v_case_a, 'Hijack'),
    '42501', 'cross-tenant: support_case_update');
  PERFORM tests.assert_raises(
    format('SELECT support_case_transition(%L, %L)', v_case_a, 'in_progress'),
    '42501', 'cross-tenant: support_case_transition');
  PERFORM tests.assert_raises(
    format('SELECT support_case_assign(%L, %L)', v_case_a, v_staff_row_a),
    '42501', 'cross-tenant: support_case_assign');
  PERFORM tests.assert_raises(
    format('SELECT support_case_escalate(%L, %L)', v_case_a, 'hijack'),
    '42501', 'cross-tenant: support_case_escalate');
  PERFORM tests.assert_raises(
    format('SELECT support_case_board(%L)', v_biz_a),
    '42501', 'cross-tenant: support_case_board');
  PERFORM tests.assert_raises(
    format('SELECT support_case_detail(%L)', v_case_a),
    '42501', 'cross-tenant: support_case_detail');
  PERFORM tests.assert_raises(
    format('SELECT support_case_journey(%L)', v_case_a),
    '42501', 'cross-tenant: support_case_journey');
  PERFORM tests.assert_raises(
    format('SELECT support_case_advance_stage(%L, %L, false)', v_case_a, 'triage'),
    '42501', 'cross-tenant: support_case_advance_stage');
  PERFORM tests.assert_raises(
    format('SELECT support_case_link(%L, %L, %L)', v_case_a, 'deal', v_deal_b),
    '42501', 'cross-tenant: support_case_link');
  PERFORM tests.assert_raises(
    format('SELECT support_case_create_task(%L, %L)', v_case_a, 'Hijack task'),
    '42501', 'cross-tenant: support_case_create_task');
  PERFORM tests.assert_raises(
    format('SELECT support_case_config(%L)', v_biz_a),
    '42501', 'cross-tenant: support_case_config');
  PERFORM tests.assert_raises(
    format('SELECT support_upsert_status(%L, %L, %L)', v_biz_a, 'hijack', 'Hijack'),
    '42501', 'cross-tenant: support_upsert_status');
  PERFORM tests.assert_raises(
    format('SELECT support_delete_status(%L, %L)', v_biz_a, 'waiting'),
    '42501', 'cross-tenant: support_delete_status');
  PERFORM tests.assert_raises(
    format('SELECT support_upsert_priority(%L, %L, %L)', v_biz_a, 'hijack', 'Hijack'),
    '42501', 'cross-tenant: support_upsert_priority');
  PERFORM tests.assert_raises(
    format('SELECT support_upsert_sla_policy(%L, %L, %L, 60, 60)', v_biz_a, 'Hijack', 'medium'),
    '42501', 'cross-tenant: support_upsert_sla_policy');
  PERFORM tests.assert_raises(
    format('SELECT support_upsert_journey_stage(%L, %L, %L)', v_biz_a, 'hijack', 'Hijack'),
    '42501', 'cross-tenant: support_upsert_journey_stage');
  PERFORM tests.assert_raises(
    format('SELECT support_insights(%L)', v_biz_a),
    '42501', 'cross-tenant: support_insights');
  PERFORM tests.assert_raises(
    format('SELECT support_ai_suggest(%L)', v_case_a),
    '42501', 'cross-tenant: support_ai_suggest');
  PERFORM tests.assert_raises(
    format('SELECT support_apply_suggestion(%L)', v_sg_a),
    '42501', 'cross-tenant: support_apply_suggestion');
  PERFORM tests.assert_raises(
    format('SELECT support_dismiss_suggestion(%L)', v_sg_b),
    '42501', 'cross-tenant: support_dismiss_suggestion');

  -- No write leaked into business A.
  PERFORM tests.assert_eq(
    format($q$ SELECT count(*)::text FROM tickets WHERE id = %L AND business_id = %L $q$, v_case_a, v_biz_a),
    ARRAY['1'], 'cross-tenant: case still belongs to business A');
  PERFORM tests.assert_eq(
    format($q$ SELECT count(*)::text FROM support_ai_suggestions WHERE id IN (%L, %L) AND status = 'proposed' $q$, v_sg_a, v_sg_b),
    ARRAY['0'], 'cross-tenant: the two proposals were not reopened');
END
$matrix$;

-- ---------------------------------------------------------------------------
-- EFFECTIVE GRANT MATRIX AFTER THE WHOLE CHAIN (including 998)
-- ---------------------------------------------------------------------------
DO $grants$
DECLARE
  v_public text[] := ARRAY[
    'support_case_create','support_case_update','support_case_transition',
    'support_case_assign','support_case_escalate','support_case_board',
    'support_case_detail','support_case_journey','support_case_advance_stage',
    'support_case_link','support_case_create_task','support_case_config',
    'support_upsert_status','support_delete_status','support_upsert_priority',
    'support_upsert_sla_policy','support_upsert_journey_stage','support_insights',
    'support_ai_suggest','support_apply_suggestion','support_dismiss_suggestion'
  ];
  v_internal text[] := ARRAY[
    'support_seed_defaults','support_validate_case_taxonomy','support_apply_sla',
    'support_sla_state','support_first_response_state','support_emit_event',
    'support_notify_staff','support_notify_roles','support_log_activity',
    'support_on_reply','support_store_suggestion'
  ];
BEGIN
  PERFORM tests.assert_eq($q$
    SELECT count(*)::text
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND (p.proname LIKE 'support\\_%' ESCAPE '\\'
           OR p.proname IN ('get_ticket_stats','get_ticket_with_replies','log_ticket_activity'))
      AND p.prosecdef
      AND COALESCE(array_to_string(p.proconfig, ','), '') NOT ILIKE
          '%search_path=pg_catalog, public, pg_temp%'
  $q$, ARRAY['0'], 'security: all support SECURITY DEFINER functions pin pg_catalog/public and pg_temp last');

  PERFORM tests.assert_eq($q$
    SELECT count(*)::text
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname LIKE 'support\_%' ESCAPE '\'
      AND has_function_privilege('anon', p.oid, 'EXECUTE')
  $q$, ARRAY['0'], 'grants: anon cannot execute any support function');

  PERFORM tests.assert_eq(format($q$
    SELECT count(*)::text
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = ANY (%L::text[])
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  $q$, v_internal), ARRAY['0'], 'grants: authenticated cannot execute internal helpers');

  PERFORM tests.assert_eq(format($q$
    SELECT count(DISTINCT p.proname)::text
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = ANY (%L::text[])
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  $q$, v_public), ARRAY['21'], 'grants: authenticated can execute all 21 public RPCs');

  PERFORM tests.assert_eq($q$
    SELECT count(*)::text
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname LIKE 'support\_%' ESCAPE '\'
      AND EXISTS (
        SELECT 1 FROM aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
        WHERE a.grantee = 0
      )
  $q$, ARRAY['0'], 'grants: PUBLIC has no EXECUTE on any support function');

  PERFORM tests.assert_eq($q$
    SELECT count(*)::text
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname LIKE 'support\_%' ESCAPE '\'
      AND NOT has_function_privilege('service_role', p.oid, 'EXECUTE')
  $q$, ARRAY['0'], 'grants: service_role can execute every support function');

  PERFORM tests.assert_eq($q$
    SELECT has_function_privilege('authenticated', p.oid, 'EXECUTE')::text
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'get_ticket_stats'
  $q$, ARRAY['false'], 'grants: authenticated cannot execute global get_ticket_stats');

  PERFORM tests.assert_eq($q$
    SELECT has_function_privilege('authenticated', p.oid, 'EXECUTE')::text
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'log_ticket_activity'
  $q$, ARRAY['false'], 'grants: authenticated cannot execute unguarded log_ticket_activity');

  PERFORM tests.assert_eq($q$
    SELECT has_function_privilege('authenticated', p.oid, 'EXECUTE')::text
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'get_ticket_with_replies'
  $q$, ARRAY['true'], 'grants: authenticated can execute tenant-guarded get_ticket_with_replies');

  PERFORM tests.assert_eq($q$
    SELECT (has_sequence_privilege('anon', 'public.support_case_number_seq', 'USAGE')
         OR has_sequence_privilege('anon', 'public.support_case_number_seq', 'SELECT'))::text
  $q$, ARRAY['false'], 'grants: anon cannot consume support case numbers directly');

  PERFORM tests.assert_eq($q$
    SELECT (has_sequence_privilege('authenticated', 'public.support_case_number_seq', 'USAGE')
         OR has_sequence_privilege('authenticated', 'public.support_case_number_seq', 'SELECT'))::text
  $q$, ARRAY['false'], 'grants: authenticated cannot consume support case numbers directly');
END
$grants$;

ROLLBACK;

\echo 'SUPPORT TENANT ISOLATION MATRIX: ALL CHECKS PASSED'
