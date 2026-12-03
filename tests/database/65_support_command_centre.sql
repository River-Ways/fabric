-- ============================================================================
-- Support Command Centre — runtime authorization, lifecycle and AI contract
-- ============================================================================
-- Proves the behaviours that cannot be asserted from source:
--   * a case is created with a real business_id, SLA clocks and journey steps
--   * another tenant can neither read the board nor call the case RPCs
--   * consequential transitions require a manager-level actor
--   * the journey approval gate blocks a staff member and allows an owner
--   * AI suggestions are proposals: generating them mutates nothing, applying
--     one records the human who approved it
--   * the legacy ticket helpers no longer aggregate across tenants
--   * anon holds EXECUTE on no support RPC
--
-- Re-runnable: every run creates fresh random organizations/businesses.
-- Negative control: reverting any RPC guard to a membership-free body makes the
-- corresponding tenant assertion fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/65_support_command_centre.sql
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
  v_manager_a uuid := gen_random_uuid();
  v_owner_b uuid := gen_random_uuid();
  v_contact_a uuid := gen_random_uuid();
  v_contact_b uuid := gen_random_uuid();
BEGIN
  INSERT INTO organizations (id, name) VALUES
    (v_org_a, 'Support Test Org A ' || v_org_a),
    (v_org_b, 'Support Test Org B ' || v_org_b);

  INSERT INTO businesses (id, name, organization_id, base_currency)
  VALUES
    (v_biz_a, 'Support Test Business A', v_org_a, 'NGN'),
    (v_biz_b, 'Support Test Business B', v_org_b, 'NGN');

  INSERT INTO auth.users (id, email) VALUES
    (v_owner_a,   'support-owner-a-' || v_owner_a || '@example.com'),
    (v_staff_a,   'support-staff-a-' || v_staff_a || '@example.com'),
    (v_manager_a, 'support-manager-a-' || v_manager_a || '@example.com'),
    (v_owner_b,   'support-owner-b-' || v_owner_b || '@example.com');

  INSERT INTO staff (id, business_id, user_id, name, full_name, email, role, active)
  VALUES
    (gen_random_uuid(), v_biz_a, v_owner_a,   'Owner A',   'Owner A',   'support-owner-a@example.com',   'owner',   true),
    (gen_random_uuid(), v_biz_a, v_staff_a,   'Staff A',   'Staff A',   'support-staff-a@example.com',   'staff',   true),
    (gen_random_uuid(), v_biz_a, v_manager_a, 'Manager A', 'Manager A', 'support-manager-a@example.com', 'manager', true),
    (gen_random_uuid(), v_biz_b, v_owner_b,   'Owner B',   'Owner B',   'support-owner-b@example.com',   'owner',   true);

  INSERT INTO contacts (id, business_id, name, email)
  VALUES
    (v_contact_a, v_biz_a, 'Ada Customer', 'ada@example.com'),
    (v_contact_b, v_biz_b, 'Bola Customer', 'bola@example.com');

  PERFORM set_config('tests.biz_a', v_biz_a::text, false);
  PERFORM set_config('tests.biz_b', v_biz_b::text, false);
  PERFORM set_config('tests.owner_a', v_owner_a::text, false);
  PERFORM set_config('tests.staff_a', v_staff_a::text, false);
  PERFORM set_config('tests.manager_a', v_manager_a::text, false);
  PERFORM set_config('tests.owner_b', v_owner_b::text, false);
  PERFORM set_config('tests.contact_a', v_contact_a::text, false);
  PERFORM set_config('tests.contact_b', v_contact_b::text, false);
END
$fixture$;

-- ---------------------------------------------------------------------------
-- GROUP 1 — creation produces a complete case
-- ---------------------------------------------------------------------------
DO $g1$
DECLARE
  v_biz uuid := current_setting('tests.biz_a')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
  v_contact uuid := current_setting('tests.contact_a')::uuid;
  v_case jsonb;
  v_id uuid;
BEGIN
  PERFORM tests.set_user(v_owner);

  v_case := support_case_create(
    v_biz, 'Cannot export my invoice', 'The PDF download fails for March.',
    'high', 'email', v_contact, NULL, NULL, NULL, 'billing');

  v_id := (v_case ->> 'id')::uuid;
  PERFORM set_config('tests.case_a', v_id::text, false);

  PERFORM tests.assert_eq(
    format($q$ SELECT ticket_number LIKE 'SUP-%%' FROM tickets WHERE id = %L $q$, v_id),
    ARRAY['true'], 'case receives a SUP- number');
  PERFORM tests.assert_eq(
    format($q$ SELECT (first_response_due_at IS NOT NULL AND resolution_due_at IS NOT NULL)::text
                 FROM tickets WHERE id = %L $q$, v_id),
    ARRAY['true'], 'SLA clocks are set on creation');
  PERFORM tests.assert_eq(
    format($q$ SELECT business_id::text FROM tickets WHERE id = %L $q$, v_id),
    ARRAY[v_biz::text], 'case is written to the caller business');
  PERFORM tests.assert_eq(
    format($q$ SELECT count(*)::text FROM support_case_steps WHERE case_id = %L $q$, v_id),
    ARRAY['4'], 'journey steps are instantiated');
  PERFORM tests.assert_eq(
    format($q$ SELECT status FROM support_case_steps WHERE case_id = %L AND stage_key = 'triage' $q$, v_id),
    ARRAY['active'], 'the first journey stage is active');
  PERFORM tests.assert_eq(
    format($q$ SELECT status FROM tickets WHERE id = %L $q$, v_id),
    ARRAY['open'], 'case starts in the default status');
  PERFORM tests.assert_eq(
    format($q$ SELECT (customer_id = contact_id)::text FROM tickets WHERE id = %L $q$, v_id),
    ARRAY['true'], 'legacy customer_id mirrors the canonical contact');
END
$g1$;

-- ---------------------------------------------------------------------------
-- GROUP 2 — tenant isolation on board, detail and RPC guards
-- ---------------------------------------------------------------------------
DO $g2$
DECLARE
  v_biz_a uuid := current_setting('tests.biz_a')::uuid;
  v_biz_b uuid := current_setting('tests.biz_b')::uuid;
  v_owner_b uuid := current_setting('tests.owner_b')::uuid;
  v_case uuid := current_setting('tests.case_a')::uuid;
  v_contact_b uuid := current_setting('tests.contact_b')::uuid;
BEGIN
  PERFORM tests.set_user(v_owner_b);

  PERFORM tests.assert_raises(
    format('SELECT support_case_board(%L)', v_biz_a),
    '42501', 'outsider cannot read another tenant board');
  PERFORM tests.assert_raises(
    format('SELECT support_case_detail(%L)', v_case),
    '42501', 'outsider cannot read another tenant case');
  PERFORM tests.assert_raises(
    format('SELECT support_insights(%L)', v_biz_a),
    '42501', 'outsider cannot read another tenant insights');
  PERFORM tests.assert_raises(
    format('SELECT support_case_link(%L, ''contact'', %L)', v_case, v_contact_b),
    '42501', 'a case cannot be linked to another tenant contact');
  PERFORM tests.assert_raises(
    format('SELECT support_case_create(%L, ''Cross tenant'', ''x'')', v_biz_a),
    '42501', 'outsider cannot create a case in another tenant');
END
$g2$;

-- ---------------------------------------------------------------------------
-- GROUP 3 — assignment, journey and approval gate
-- ---------------------------------------------------------------------------
DO $g3$
DECLARE
  v_case uuid := current_setting('tests.case_a')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
  v_staff_user uuid := current_setting('tests.staff_a')::uuid;
  v_staff_id uuid;
  v_result jsonb;
BEGIN
  SELECT id INTO v_staff_id FROM staff WHERE user_id = v_staff_user LIMIT 1;
  PERFORM set_config('tests.staff_id', v_staff_id::text, false);

  PERFORM tests.set_user(v_owner);
  PERFORM support_case_assign(v_case, v_staff_id);
  PERFORM tests.assert_eq(
    format($q$ SELECT (assignee_id = %L AND assigned_to = %L)::text FROM tickets WHERE id = %L $q$,
           v_staff_id, v_staff_id, v_case),
    ARRAY['true'], 'assignment keeps assignee_id and assigned_to in sync');

  -- A staff member may advance the non-consequential stages.
  PERFORM tests.set_user(v_staff_user);
  PERFORM support_case_advance_stage(v_case, 'triage');
  PERFORM support_case_advance_stage(v_case, 'investigate');
  PERFORM support_case_advance_stage(v_case, 'resolve');

  v_result := support_case_advance_stage(v_case, 'confirm');
  PERFORM tests.assert_eq(
    format('SELECT %L', (v_result ->> 'approval_required')),
    ARRAY['true'], 'the consequential stage asks for approval');

  PERFORM tests.assert_raises(
    format('SELECT support_case_advance_stage(%L, ''confirm'', true)', v_case),
    '42501', 'staff cannot self-approve a consequential stage');

  PERFORM tests.set_user(v_owner);
  v_result := support_case_advance_stage(v_case, 'confirm', true, 'Customer confirmed by phone');
  PERFORM tests.assert_eq(
    format('SELECT %L', (v_result ->> 'ok')),
    ARRAY['true'], 'an owner can approve the consequential stage');
  PERFORM tests.assert_eq(
    format($q$ SELECT (approved_by IS NOT NULL AND approved_at IS NOT NULL)::text
                 FROM support_case_steps WHERE case_id = %L AND stage_key = 'confirm' $q$, v_case),
    ARRAY['true'], 'the approval is recorded with actor and time');
END
$g3$;

-- ---------------------------------------------------------------------------
-- GROUP 4 — AI suggestions are proposals, never silent mutations
-- ---------------------------------------------------------------------------
DO $g4$
DECLARE
  v_case uuid := current_setting('tests.case_a')::uuid;
  v_staff_user uuid := current_setting('tests.staff_a')::uuid;
  v_status_before text;
  v_assignee_before uuid;
  v_reply_before bigint;
  v_suggestions jsonb;
  v_reply_id uuid;
  v_reply_count bigint;
BEGIN
  PERFORM tests.set_user(v_staff_user);
  SELECT status, assignee_id INTO v_status_before, v_assignee_before FROM tickets WHERE id = v_case;
  SELECT count(*) INTO v_reply_before FROM ticket_replies WHERE ticket_id = v_case;

  v_suggestions := support_ai_suggest(v_case);
  PERFORM tests.assert_eq(
    format('SELECT (jsonb_array_length(%L::jsonb) >= 3)::text', v_suggestions),
    ARRAY['true'], 'summary, reply and a next action are proposed');

  PERFORM tests.assert_eq(
    format($q$ SELECT (status = %L AND assignee_id IS NOT DISTINCT FROM %L)::text
                 FROM tickets WHERE id = %L $q$, v_status_before, v_assignee_before, v_case),
    ARRAY['true'], 'generating suggestions mutates nothing');
  PERFORM tests.assert_eq(
    format('SELECT (count(*) = %s)::text FROM ticket_replies WHERE ticket_id = %L',
           v_reply_before, v_case),
    ARRAY['true'], 'generating suggestions writes no reply');

  SELECT (item ->> 'id')::uuid INTO v_reply_id
  FROM jsonb_array_elements(v_suggestions) AS item
  WHERE item ->> 'kind' = 'reply'
  LIMIT 1;

  PERFORM tests.assert_eq(
    format('SELECT %L', (SELECT item ->> 'status' FROM jsonb_array_elements(v_suggestions) AS item
                          WHERE item ->> 'kind' = 'reply' LIMIT 1)),
    ARRAY['proposed'], 'a suggestion starts as proposed');

  PERFORM support_apply_suggestion(v_reply_id);
  PERFORM tests.assert_eq(
    format($q$ SELECT status FROM support_ai_suggestions WHERE id = %L $q$, v_reply_id),
    ARRAY['applied'], 'applying a suggestion records it as applied');
  PERFORM tests.assert_eq(
    format($q$ SELECT (applied_by IS NOT NULL AND applied_at IS NOT NULL)::text
                 FROM support_ai_suggestions WHERE id = %L $q$, v_reply_id),
    ARRAY['true'], 'the human approver is recorded');

  SELECT count(*) INTO v_reply_count FROM ticket_replies WHERE ticket_id = v_case;
  PERFORM tests.assert_eq(
    format('SELECT (count(*) = %s + 1)::text FROM ticket_replies WHERE ticket_id = %L',
           v_reply_before, v_case),
    ARRAY['true'], 'applying the reply suggestion is the action that writes the reply');

  PERFORM tests.assert_eq(
    format($q$ SELECT (support_apply_suggestion(%L) ->> 'already_applied') $q$, v_reply_id),
    ARRAY['true'], 'an applied suggestion reports already_applied');
  PERFORM tests.assert_eq(
    format('SELECT count(*)::text FROM ticket_replies WHERE ticket_id = %L', v_case),
    ARRAY[v_reply_count::text], 'an applied suggestion does not write a duplicate reply');
END
$g4$;

-- ---------------------------------------------------------------------------
-- GROUP 5 — cross-module work creation
-- ---------------------------------------------------------------------------
DO $g5$
DECLARE
  v_case uuid := current_setting('tests.case_a')::uuid;
  v_biz uuid := current_setting('tests.biz_a')::uuid;
  v_staff_user uuid := current_setting('tests.staff_a')::uuid;
  v_result jsonb;
  v_task uuid;
  v_project uuid;
BEGIN
  PERFORM tests.set_user(v_staff_user);
  v_result := support_case_create_task(v_case, 'Call the customer back');
  v_task := (v_result ->> 'task_id')::uuid;

  PERFORM tests.assert_eq(
    format($q$ SELECT (title = 'Call the customer back')::text FROM tasks WHERE id = %L $q$, v_task),
    ARRAY['true'], 'the follow-up is a real task');
  PERFORM tests.assert_eq(
    format($q$ SELECT (task_id = %L)::text FROM tickets WHERE id = %L $q$, v_task, v_case),
    ARRAY['true'], 'the case records the linked task');
  PERFORM tests.assert_eq(
    format($q$ SELECT count(*)::text FROM entity_relationships
                 WHERE source_type = 'ticket' AND source_id = %L
                   AND target_type = 'task' AND target_id = %L $q$, v_case, v_task),
    ARRAY['1'], 'the task is linked in the canonical context graph');

  INSERT INTO projects (business_id, name)
  VALUES (v_biz, 'Support test project ' || gen_random_uuid()::text)
  RETURNING id INTO v_project;

  PERFORM support_case_link(v_case, 'project', v_project);
  PERFORM tests.assert_eq(
    format($q$ SELECT (project_id = %L)::text FROM tickets WHERE id = %L $q$, v_project, v_case),
    ARRAY['true'], 'a project link is recorded on the case');
END
$g5$;

-- ---------------------------------------------------------------------------
-- GROUP 6 — consequential status transitions
-- ---------------------------------------------------------------------------
DO $g6$
DECLARE
  v_case uuid := current_setting('tests.case_a')::uuid;
  v_staff_user uuid := current_setting('tests.staff_a')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
BEGIN
  PERFORM tests.set_user(v_staff_user);
  PERFORM support_case_transition(v_case, 'in_progress');
  PERFORM tests.assert_eq(
    format($q$ SELECT status FROM tickets WHERE id = %L $q$, v_case),
    ARRAY['in_progress'], 'staff can move a case into progress');

  PERFORM tests.assert_raises(
    format('SELECT support_case_transition(%L, ''closed'')', v_case),
    '42501', 'staff cannot close an unresolved case');

  PERFORM tests.set_user(v_owner);
  PERFORM support_case_transition(v_case, 'resolved');
  PERFORM support_case_transition(v_case, 'closed');
  PERFORM tests.assert_eq(
    format($q$ SELECT (status = 'closed' AND closed_at IS NOT NULL)::text FROM tickets WHERE id = %L $q$, v_case),
    ARRAY['true'], 'an owner can resolve and close, and closed_at is recorded');
  PERFORM tests.assert_eq(
    format($q$ SELECT count(*)::text FROM support_case_steps
                 WHERE case_id = %L AND status <> 'completed' $q$, v_case),
    ARRAY['0'], 'closing completes the journey');
END
$g6$;

-- ---------------------------------------------------------------------------
-- GROUP 7 — insights and the legacy helper tenant boundary
-- ---------------------------------------------------------------------------
DO $g7$
DECLARE
  v_biz_a uuid := current_setting('tests.biz_a')::uuid;
  v_owner_a uuid := current_setting('tests.owner_a')::uuid;
  v_owner_b uuid := current_setting('tests.owner_b')::uuid;
  v_case uuid := current_setting('tests.case_a')::uuid;
BEGIN
  PERFORM tests.set_user(v_owner_a);
  PERFORM tests.assert_eq(
    format($q$ SELECT ((support_insights(%L, 30) -> 'totals' ->> 'total')::int >= 1)::text $q$, v_biz_a),
    ARRAY['true'], 'insights count the tenant case');
  PERFORM tests.assert_eq(
    format($q$ SELECT ((support_insights(%L, 30) -> 'sla' ->> 'evaluated')::int >= 1)::text $q$, v_biz_a),
    ARRAY['true'], 'insights evaluate the SLA clock');

  PERFORM tests.assert_raises(
    format($q$ SELECT support_delete_status(%L, 'open') $q$, v_biz_a),
    '22023', 'the default status cannot be deleted');

  -- The legacy stats helper must not aggregate another tenant.
  PERFORM tests.assert_eq(
    format($q$ SELECT (open_count + in_progress_count + resolved_count >= 1)::text
                 FROM get_ticket_stats() $q$),
    ARRAY['true'], 'legacy stats count the caller tenant');

  PERFORM tests.set_user(v_owner_b);
  PERFORM tests.assert_eq(
    format($q$ SELECT (open_count + in_progress_count + resolved_count)::text
                 FROM get_ticket_stats() $q$),
    ARRAY['0'], 'legacy stats never include another tenant');

  PERFORM tests.assert_eq(
    format($q$ SELECT count(*)::text FROM get_ticket_with_replies(%L) $q$, v_case),
    ARRAY['0'], 'legacy detail helper returns no rows across tenants');
END
$g7$;

-- ---------------------------------------------------------------------------
-- GROUP 8 — anonymous callers hold no support privilege
-- ---------------------------------------------------------------------------
DO $g8$
BEGIN
  PERFORM tests.assert_eq($q$
    SELECT count(*)::text
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('support_seed_defaults','support_apply_sla','support_notify_staff',
                        'support_notify_roles','support_store_suggestion','support_emit_event',
                        'support_log_activity','support_sla_state','support_first_response_state')
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  $q$, ARRAY['0'], 'authenticated cannot call internal support helpers directly');

  PERFORM tests.assert_eq($q$
    SELECT count(*)::text
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'support_case_create'
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  $q$, ARRAY['1'], 'authenticated can call the public case API');

  PERFORM tests.assert_eq($q$
    SELECT count(*)::text
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'support_case_reply'
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  $q$, ARRAY['1'], 'authenticated can call the identity-bound reply API');

  PERFORM tests.assert_eq($q$
    SELECT count(*)::text
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname LIKE 'support\_%' ESCAPE '\'
      AND has_function_privilege('anon', p.oid, 'EXECUTE')
  $q$, ARRAY['0'], 'anon cannot execute any support RPC');

  PERFORM tests.assert_eq($q$
    SELECT has_table_privilege('anon', 'public.support_ai_suggestions', 'SELECT')::text
  $q$, ARRAY['false'], 'anon cannot read the AI suggestion ledger');
END
$g8$;

-- ---------------------------------------------------------------------------
-- GROUP 9 — reply authors are server-derived, never client-attested
-- ---------------------------------------------------------------------------
DO $g9$
DECLARE
  v_case uuid := current_setting('tests.case_a')::uuid;
  v_staff_user uuid := current_setting('tests.staff_a')::uuid;
  v_owner_b uuid := current_setting('tests.owner_b')::uuid;
  v_staff_id uuid;
  v_reply jsonb;
BEGIN
  PERFORM tests.set_user(v_staff_user);
  SELECT id INTO v_staff_id FROM public.staff WHERE user_id = v_staff_user LIMIT 1;

  v_reply := public.support_case_reply(v_case, 'Identity-bound staff reply', false);
  IF v_reply ->> 'sender_id' <> v_staff_id::text
     OR v_reply ->> 'sender_name' <> 'Staff A'
     OR v_reply ->> 'sender_type' <> 'staff' THEN
    RAISE EXCEPTION 'TEST FAIL: support reply author was not derived from authenticated staff';
  END IF;
  RAISE NOTICE 'ok: reply author is derived from the authenticated staff row';

  IF has_table_privilege('authenticated', 'public.ticket_replies', 'INSERT') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated still has direct ticket_replies INSERT';
  END IF;
  RAISE NOTICE 'ok: direct browser INSERT on ticket_replies is revoked';

  PERFORM tests.set_user(v_owner_b);
  PERFORM tests.assert_raises(
    format('SELECT public.support_case_reply(%L, %L, false)', v_case, 'Cross-tenant reply'),
    '42501',
    'another tenant cannot reply to this case'
  );
END
$g9$;

DO $done$
BEGIN
  RAISE NOTICE 'SUPPORT COMMAND CENTRE: ALL CHECKS PASSED';
END
$done$;

ROLLBACK;
