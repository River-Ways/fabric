-- ============================================================================
-- Support Command Centre - P1 remediation regression suite
-- ============================================================================
-- Covers the eight validated P1 findings:
--   1. direct-write cross-tenant links + scoped readers
--   2. approval-required steps block resolution
--   3. proposal application is idempotent (concurrency: .sh test)
--   4. (frontend) actions bind to the displayed detail case (Vitest)
--   5. support_case_config exposes the `key` field
--   6. service_role with/without a user JWT
--   7. custom priorities map to valid task priorities
--   8. ordered journey progression
--
-- Runs in one transaction and rolls back. Re-runnable.
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/67_support_p1_remediation.sql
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
  v_staff_b uuid := gen_random_uuid();
  v_staff_row_owner_a uuid := gen_random_uuid();
  v_staff_row_a uuid := gen_random_uuid();
  v_staff_row_owner_b uuid := gen_random_uuid();
  v_staff_row_b uuid := gen_random_uuid();
  v_contact_a uuid := gen_random_uuid();
  v_contact_b uuid := gen_random_uuid();
  v_deal_a uuid := gen_random_uuid();
  v_deal_b uuid := gen_random_uuid();
  v_task_a uuid := gen_random_uuid();
  v_task_b uuid := gen_random_uuid();
  v_project_a uuid := gen_random_uuid();
  v_project_b uuid := gen_random_uuid();
  v_conv_a uuid := gen_random_uuid();
  v_conv_b uuid := gen_random_uuid();
  v_sla_a uuid := gen_random_uuid();
  v_sla_b uuid := gen_random_uuid();
BEGIN
  INSERT INTO organizations (id, name) VALUES
    (v_org_a, 'P1 Org A ' || v_org_a),
    (v_org_b, 'P1 Org B ' || v_org_b);

  INSERT INTO businesses (id, name, organization_id, base_currency) VALUES
    (v_biz_a, 'P1 Business A', v_org_a, 'NGN'),
    (v_biz_b, 'P1 Business B', v_org_b, 'NGN');

  INSERT INTO auth.users (id, email) VALUES
    (v_owner_a, 'p1-owner-a-' || v_owner_a || '@example.com'),
    (v_staff_a, 'p1-staff-a-' || v_staff_a || '@example.com'),
    (v_owner_b, 'p1-owner-b-' || v_owner_b || '@example.com'),
    (v_staff_b, 'p1-staff-b-' || v_staff_b || '@example.com');

  INSERT INTO staff (id, business_id, user_id, name, full_name, email, role, active) VALUES
    (v_staff_row_owner_a, v_biz_a, v_owner_a, 'Owner A', 'Owner A', 'p1-owner-a@example.com', 'owner', true),
    (v_staff_row_a, v_biz_a, v_staff_a, 'Staff A', 'Staff A', 'p1-staff-a@example.com', 'staff', true),
    (v_staff_row_owner_b, v_biz_b, v_owner_b, 'Owner B', 'Owner B', 'p1-owner-b@example.com', 'owner', true),
    (v_staff_row_b, v_biz_b, v_staff_b, 'Staff B', 'Staff B', 'p1-staff-b@example.com', 'staff', true);

  INSERT INTO contacts (id, business_id, name, email) VALUES
    (v_contact_a, v_biz_a, 'P1 Contact A', 'p1-contact-a@example.com'),
    (v_contact_b, v_biz_b, 'P1 Contact B', 'p1-contact-b@example.com');

  INSERT INTO deals (id, business_id, title) VALUES
    (v_deal_a, v_biz_a, 'P1 Deal A'),
    (v_deal_b, v_biz_b, 'P1 Deal B');

  INSERT INTO tasks (id, business_id, title, status, priority, created_by) VALUES
    (v_task_a, v_biz_a, 'P1 Task A', 'todo', 'medium', v_staff_row_owner_a),
    (v_task_b, v_biz_b, 'P1 Task B', 'todo', 'medium', v_staff_row_owner_b);

  INSERT INTO projects (id, business_id, name) VALUES
    (v_project_a, v_biz_a, 'P1 Project A'),
    (v_project_b, v_biz_b, 'P1 Project B');

  INSERT INTO chat_conversations (id, business_id, client_name) VALUES
    (v_conv_a, v_biz_a, 'P1 Conversation A'),
    (v_conv_b, v_biz_b, 'P1 Conversation B');

  INSERT INTO support_sla_policies
    (id, business_id, name, priority_key, first_response_minutes, resolution_minutes, is_default)
  VALUES
    (v_sla_a, v_biz_a, 'P1 SLA A', 'high', 30, 240, false),
    (v_sla_b, v_biz_b, 'P1 SLA B', 'high', 30, 240, false);

  PERFORM set_config('tests.biz_a', v_biz_a::text, false);
  PERFORM set_config('tests.biz_b', v_biz_b::text, false);
  PERFORM set_config('tests.owner_a', v_owner_a::text, false);
  PERFORM set_config('tests.staff_a', v_staff_a::text, false);
  PERFORM set_config('tests.owner_b', v_owner_b::text, false);
  PERFORM set_config('tests.staff_b', v_staff_b::text, false);
  PERFORM set_config('tests.staff_row_owner_a', v_staff_row_owner_a::text, false);
  PERFORM set_config('tests.staff_row_a', v_staff_row_a::text, false);
  PERFORM set_config('tests.staff_row_owner_b', v_staff_row_owner_b::text, false);
  PERFORM set_config('tests.staff_row_b', v_staff_row_b::text, false);
  PERFORM set_config('tests.contact_a', v_contact_a::text, false);
  PERFORM set_config('tests.contact_b', v_contact_b::text, false);
  PERFORM set_config('tests.deal_a', v_deal_a::text, false);
  PERFORM set_config('tests.deal_b', v_deal_b::text, false);
  PERFORM set_config('tests.task_a', v_task_a::text, false);
  PERFORM set_config('tests.task_b', v_task_b::text, false);
  PERFORM set_config('tests.project_a', v_project_a::text, false);
  PERFORM set_config('tests.project_b', v_project_b::text, false);
  PERFORM set_config('tests.conv_a', v_conv_a::text, false);
  PERFORM set_config('tests.conv_b', v_conv_b::text, false);
  PERFORM set_config('tests.sla_a', v_sla_a::text, false);
  PERFORM set_config('tests.sla_b', v_sla_b::text, false);
END
$fixture$;

-- ---------------------------------------------------------------------------
-- SETUP: custom priority, four cases, and a direct proposal
-- ---------------------------------------------------------------------------
DO $setup$
DECLARE
  v_biz uuid := current_setting('tests.biz_a')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
  v_contact uuid := current_setting('tests.contact_a')::uuid;
  v_staff_row uuid := current_setting('tests.staff_row_a')::uuid;
  v_case jsonb;
  v_case_id uuid;
  v_sg_id uuid;
BEGIN
  PERFORM tests.set_user(v_owner);

  PERFORM tests.assert_eq(
    format($q$ SELECT (support_upsert_priority(%L, 'critical', 'Critical', 5, false) ->> 'ok') $q$, v_biz),
    ARRAY['true'], 'setup: custom priority critical');

  v_case := support_case_create(
    v_biz, 'P1 remediation case', 'Direct-write and reader fixture.',
    'high', 'in_app', v_contact, NULL, NULL, v_staff_row, 'billing');
  v_case_id := (v_case ->> 'id')::uuid;
  PERFORM set_config('tests.case_a1', v_case_id::text, false);

  v_case := support_case_create(
    v_biz, 'P1 approval case', 'Approval-required journey fixture.',
    'high', 'in_app', NULL, 'Approval Customer', 'approval@example.com', v_staff_row, 'billing');
  PERFORM set_config('tests.case_a2', (v_case ->> 'id')::text, false);

  v_case := support_case_create(
    v_biz, 'P1 ordered journey case', 'Ordered progression fixture.',
    'high', 'in_app', NULL, 'Order Customer', 'order@example.com', v_staff_row, 'billing');
  PERFORM set_config('tests.case_a3', (v_case ->> 'id')::text, false);

  v_case := support_case_create(
    v_biz, 'P1 critical priority case', 'Custom priority fixture.',
    'critical', 'in_app', NULL, 'Critical Customer', 'critical@example.com', v_staff_row, 'billing');
  PERFORM set_config('tests.case_a4', (v_case ->> 'id')::text, false);

  INSERT INTO support_ai_suggestions
    (business_id, case_id, kind, title, body, evidence, action, confidence,
     status, suggestion_key, proposed_by)
  VALUES
    (v_biz, v_case_id, 'reply', 'P1 idempotent proposal', 'P1 idempotent note',
     '{}'::jsonb, '{"type":"internal_note","text":"P1 idempotent note"}'::jsonb,
     0.9, 'proposed', 'p1-idem-' || gen_random_uuid(),
     current_setting('tests.staff_row_owner_a')::uuid)
  RETURNING id INTO v_sg_id;
  PERFORM set_config('tests.suggestion_id', v_sg_id::text, false);
END
$setup$;

-- ---------------------------------------------------------------------------
-- 1. RPC LINK GUARD + DIRECT-WRITE BOUNDARY (authenticated member)
-- ---------------------------------------------------------------------------
DO $direct_user$ BEGIN PERFORM tests.set_user(current_setting('tests.staff_a')::uuid); END $direct_user$;

SET LOCAL ROLE authenticated;

DO $rpc_cross_tenant$
DECLARE
  v_case uuid := current_setting('tests.case_a1')::uuid;
  v_contact_b uuid := current_setting('tests.contact_b')::uuid;
  v_staff_b uuid := current_setting('tests.staff_row_b')::uuid;
  v_deal_b uuid := current_setting('tests.deal_b')::uuid;
  v_task_b uuid := current_setting('tests.task_b')::uuid;
  v_project_b uuid := current_setting('tests.project_b')::uuid;
  v_conv_b uuid := current_setting('tests.conv_b')::uuid;
BEGIN
  PERFORM tests.assert_raises(
    format('SELECT support_case_link(%L, ''contact'', %L)', v_case, v_contact_b),
    '42501', 'rpc link: cross-tenant contact is rejected');
  PERFORM tests.assert_raises(
    format('SELECT support_case_link(%L, ''deal'', %L)', v_case, v_deal_b),
    '42501', 'rpc link: cross-tenant deal is rejected');
  PERFORM tests.assert_raises(
    format('SELECT support_case_link(%L, ''task'', %L)', v_case, v_task_b),
    '42501', 'rpc link: cross-tenant task is rejected');
  PERFORM tests.assert_raises(
    format('SELECT support_case_link(%L, ''project'', %L)', v_case, v_project_b),
    '42501', 'rpc link: cross-tenant project is rejected');
  PERFORM tests.assert_raises(
    format('SELECT support_case_link(%L, ''conversation'', %L)', v_case, v_conv_b),
    '42501', 'rpc link: cross-tenant conversation is rejected');
  PERFORM tests.assert_raises(
    format('SELECT support_case_assign(%L, %L)', v_case, v_staff_b),
    '42501', 'rpc assign: cross-tenant assignee is rejected');
END
$rpc_cross_tenant$;

DO $rpc_positive$
DECLARE
  v_case uuid := current_setting('tests.case_a1')::uuid;
  v_contact_a uuid := current_setting('tests.contact_a')::uuid;
  v_staff_a uuid := current_setting('tests.staff_row_a')::uuid;
  v_deal_a uuid := current_setting('tests.deal_a')::uuid;
  v_task_a uuid := current_setting('tests.task_a')::uuid;
  v_project_a uuid := current_setting('tests.project_a')::uuid;
  v_conv_a uuid := current_setting('tests.conv_a')::uuid;
BEGIN
  PERFORM support_case_link(v_case, 'contact', v_contact_a);
  PERFORM support_case_link(v_case, 'deal', v_deal_a);
  PERFORM support_case_link(v_case, 'task', v_task_a);
  PERFORM support_case_link(v_case, 'project', v_project_a);
  PERFORM support_case_link(v_case, 'conversation', v_conv_a);
  PERFORM support_case_assign(v_case, v_staff_a);

  PERFORM tests.assert_eq(
    format($q$
      SELECT (contact_id = %L AND customer_id = %L AND assignee_id = %L
          AND deal_id = %L AND task_id = %L AND project_id = %L AND conversation_id = %L)::text
      FROM tickets WHERE id = %L
    $q$, v_contact_a, v_contact_a, v_staff_a, v_deal_a, v_task_a, v_project_a, v_conv_a, v_case),
    ARRAY['true'], 'rpc link: same-business links are accepted');
END
$rpc_positive$;

DO $legacy_mirror$
DECLARE
  v_case uuid := current_setting('tests.case_a1')::uuid;
  v_contact_a uuid := current_setting('tests.contact_a')::uuid;
BEGIN
  PERFORM support_case_link(v_case, 'contact', v_contact_a);
  PERFORM tests.assert_eq(
    format($q$ SELECT (contact_id = %L AND customer_id = %L)::text FROM tickets WHERE id = %L $q$,
      v_contact_a, v_contact_a, v_case),
    ARRAY['true'], 'legacy: contact link mirrors into customer_id');
END
$legacy_mirror$;

DO $direct_write_boundary$
DECLARE
  v_biz uuid := current_setting('tests.biz_a')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
  v_staff uuid := current_setting('tests.staff_a')::uuid;
  v_staff_row uuid := current_setting('tests.staff_row_a')::uuid;
  v_sla_b uuid := current_setting('tests.sla_b')::uuid;
  v_case uuid;
  v_rating integer;
BEGIN
  PERFORM tests.set_user(v_owner);
  v_case := (support_case_create(
    v_biz, 'Direct-write boundary case', 'Approval-required direct-write fixture.',
    'high', 'in_app', NULL, 'Boundary Customer', 'boundary@example.com', v_staff_row, 'billing'
  ) ->> 'id')::uuid;
  PERFORM support_case_advance_stage(v_case, 'triage', false);
  PERFORM support_case_advance_stage(v_case, 'investigate', false);
  PERFORM support_case_advance_stage(v_case, 'resolve', false);

  PERFORM tests.set_user(v_staff);
  PERFORM tests.assert_raises(
    format('UPDATE tickets SET status = ''resolved'', resolved_at = now() WHERE id = %L', v_case),
    '42501', 'direct write: lifecycle update is denied');
  PERFORM tests.assert_raises(
    format('UPDATE tickets SET subject = ''forged'' WHERE id = %L', v_case),
    '42501', 'direct write: non-rating column update is denied');
  PERFORM tests.assert_raises(
    format('UPDATE tickets SET sla_policy_id = %L WHERE id = %L', v_sla_b, v_case),
    '42501', 'direct write: SLA policy update is denied');
  PERFORM tests.assert_raises(
    format('DELETE FROM tickets WHERE id = %L', v_case),
    '42501', 'direct write: delete is denied');
  PERFORM tests.assert_raises(
    format($q$ INSERT INTO tickets (business_id, subject, status, priority, resolved_at, first_response_at)
      VALUES (%L, 'Forged resolved case', 'resolved', 'medium', now(), now()) $q$, v_biz),
    '42501', 'direct write: terminal insert is denied');

  PERFORM tests.assert_eq(
    format($q$ SELECT (status = 'active' AND approved_at IS NULL)::text
      FROM support_case_steps WHERE case_id = %L AND stage_key = 'confirm' $q$, v_case),
    ARRAY['true'], 'direct write: approval step remains active and unapproved');

  UPDATE tickets SET satisfaction_rating = 4 WHERE id = v_case;
  SELECT satisfaction_rating INTO v_rating FROM tickets WHERE id = v_case;
  IF v_rating IS DISTINCT FROM 4 THEN
    RAISE EXCEPTION 'TEST FAIL: satisfaction_rating update did not persist';
  END IF;
  RAISE NOTICE 'ok: satisfaction rating update is allowed';

  INSERT INTO ticket_replies (ticket_id, sender_type, sender_id, sender_name, content, is_internal)
  VALUES (v_case, 'staff', v_staff_row, 'Staff A', 'reply after boundary', false);
  PERFORM tests.assert_eq(
    format($q$ SELECT (first_response_at IS NOT NULL)::text FROM tickets WHERE id = %L $q$, v_case),
    ARRAY['true'], 'direct reply: trigger still records first response');

  PERFORM tests.set_user(v_owner);
  PERFORM support_case_advance_stage(v_case, 'confirm', true);
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_transition(%L, 'resolved') ->> 'ok') $q$, v_case),
    ARRAY['true'], 'authorized lifecycle: resolution succeeds after approval');
  PERFORM tests.assert_eq(
    format($q$ SELECT (status = 'resolved')::text FROM tickets WHERE id = %L $q$, v_case),
    ARRAY['true'], 'authorized lifecycle: case is resolved');
END
$direct_write_boundary$;

DO $no_contact_create$
DECLARE
  v_biz uuid := current_setting('tests.biz_a')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
  v_case jsonb;
BEGIN
  PERFORM tests.set_user(v_owner);
  v_case := support_case_create(
    v_biz,
    '[Self-audit] No contact case',
    'SelfAudit routes findings without a contact.',
    'medium', 'in_app', NULL, NULL, NULL, NULL, 'system'
  );
  PERFORM tests.assert_eq(
    format($q$ SELECT (contact_id IS NULL AND customer_id IS NULL
        AND customer_name IS NULL AND customer_email IS NULL
        AND status = 'open' AND priority = 'medium' AND category = 'system')::text
      FROM tickets WHERE id = %L $q$, (v_case ->> 'id')::uuid),
    ARRAY['true'], 'no-contact: SelfAudit-style case creation succeeds');
END
$no_contact_create$;

DO $effective_privileges$
BEGIN
  PERFORM tests.assert_eq(
    $q$ SELECT has_table_privilege('authenticated', 'public.tickets', 'INSERT')::text $q$,
    ARRAY['false'], 'privileges: authenticated has no table INSERT');
  PERFORM tests.assert_eq(
    $q$ SELECT has_table_privilege('authenticated', 'public.tickets', 'UPDATE')::text $q$,
    ARRAY['false'], 'privileges: authenticated has no table UPDATE');
  PERFORM tests.assert_eq(
    $q$ SELECT has_table_privilege('authenticated', 'public.tickets', 'DELETE')::text $q$,
    ARRAY['false'], 'privileges: authenticated has no table DELETE');
  PERFORM tests.assert_eq(
    $q$ SELECT has_column_privilege('authenticated', 'public.tickets', 'status', 'UPDATE')::text $q$,
    ARRAY['false'], 'privileges: authenticated cannot update status');
  PERFORM tests.assert_eq(
    $q$ SELECT has_column_privilege('authenticated', 'public.tickets', 'subject', 'UPDATE')::text $q$,
    ARRAY['false'], 'privileges: authenticated cannot update subject');
  PERFORM tests.assert_eq(
    $q$ SELECT has_column_privilege('authenticated', 'public.tickets', 'satisfaction_rating', 'UPDATE')::text $q$,
    ARRAY['true'], 'privileges: authenticated can update satisfaction_rating');
  PERFORM tests.assert_eq(
    $q$ SELECT has_table_privilege('authenticated', 'public.tickets', 'SELECT')::text $q$,
    ARRAY['true'], 'privileges: authenticated retains SELECT');
  PERFORM tests.assert_eq(
    $q$ SELECT has_table_privilege('service_role', 'public.tickets', 'INSERT')::text $q$,
    ARRAY['true'], 'privileges: service_role retains INSERT');
  PERFORM tests.assert_eq(
    $q$ SELECT has_table_privilege('service_role', 'public.tickets', 'UPDATE')::text $q$,
    ARRAY['true'], 'privileges: service_role retains UPDATE');
  PERFORM tests.assert_eq(
    $q$ SELECT has_table_privilege('anon', 'public.tickets', 'UPDATE')::text $q$,
    ARRAY['false'], 'privileges: anon has no UPDATE');
END
$effective_privileges$;

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 1b. PRIVILEGED READERS DO NOT EXPOSE A LINKED FOREIGN ROW
-- ---------------------------------------------------------------------------
DO $reader_setup$
DECLARE
  v_case uuid := current_setting('tests.case_a1')::uuid;
  v_contact_b uuid := current_setting('tests.contact_b')::uuid;
  v_staff_b uuid := current_setting('tests.staff_row_b')::uuid;
BEGIN
  -- Simulate a legacy/bad row that predates the trigger. This is the only way
  -- to prove the reader itself is scoped, rather than relying on the writer.
  SET LOCAL session_replication_role = replica;
  UPDATE tickets SET contact_id = v_contact_b, assignee_id = v_staff_b WHERE id = v_case;
  SET LOCAL session_replication_role = origin;

  PERFORM tests.assert_eq(
    format($q$ SELECT (contact_id = %L AND assignee_id = %L)::text FROM tickets WHERE id = %L $q$,
      v_contact_b, v_staff_b, v_case),
    ARRAY['true'], 'reader setup: the bad link exists in the raw row');
END
$reader_setup$;

DO $reader_asserts$
DECLARE
  v_biz uuid := current_setting('tests.biz_a')::uuid;
  v_case uuid := current_setting('tests.case_a1')::uuid;
BEGIN
  PERFORM tests.set_user(current_setting('tests.owner_a')::uuid);

  PERFORM tests.assert_eq(
    format($q$
      SELECT ((c ->> 'contact_name') IS NULL AND (c ->> 'assignee_name') IS NULL)::text
      FROM jsonb_array_elements(support_case_board(%L) -> 'cases') c
      WHERE c ->> 'id' = %L
    $q$, v_biz, v_case),
    ARRAY['true'], 'reader: board does not expose a foreign contact or assignee');

  PERFORM tests.assert_eq(
    format($q$
      SELECT ((support_case_detail(%L) ->> 'contact') IS NULL
          AND (support_case_detail(%L) ->> 'assignee_name') IS NULL)::text
    $q$, v_case, v_case),
    ARRAY['true'], 'reader: detail does not expose a foreign contact or assignee');

  UPDATE tickets SET contact_id = NULL, assignee_id = NULL WHERE id = v_case;
END
$reader_asserts$;

-- ---------------------------------------------------------------------------
-- 2. APPROVAL-REQUIRED JOURNEY STEP BLOCKS RESOLUTION
-- ---------------------------------------------------------------------------
DO $approval$
DECLARE
  v_case uuid := current_setting('tests.case_a2')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
  v_staff uuid := current_setting('tests.staff_a')::uuid;
  v_owner_row uuid := current_setting('tests.staff_row_owner_a')::uuid;
BEGIN
  PERFORM tests.set_user(v_owner);
  PERFORM support_case_advance_stage(v_case, 'triage', false);
  PERFORM support_case_advance_stage(v_case, 'investigate', false);
  PERFORM support_case_advance_stage(v_case, 'resolve', false);

  PERFORM tests.assert_eq(
    format($q$ SELECT (status = 'active' AND approved_at IS NULL)::text
      FROM support_case_steps WHERE case_id = %L AND stage_key = 'confirm' $q$, v_case),
    ARRAY['true'], 'approval: confirm is active and unapproved');

  PERFORM tests.set_user(v_staff);
  PERFORM tests.assert_raises(
    format('SELECT support_case_transition(%L, ''resolved'')', v_case),
    '42501', 'approval: staff cannot resolve past an unapproved step');

  PERFORM tests.assert_eq(
    format($q$ SELECT (status <> 'resolved')::text FROM tickets WHERE id = %L $q$, v_case),
    ARRAY['true'], 'approval: failed resolution did not change the case');

  PERFORM tests.set_user(v_owner);
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_advance_stage(%L, 'confirm', true) ->> 'ok') $q$, v_case),
    ARRAY['true'], 'approval: manager explicitly approves confirm');
  PERFORM tests.assert_eq(
    format($q$ SELECT (approved_by = %L AND approved_at IS NOT NULL)::text
      FROM support_case_steps WHERE case_id = %L AND stage_key = 'confirm' $q$, v_owner_row, v_case),
    ARRAY['true'], 'approval: approved_by and approved_at are recorded');
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_transition(%L, 'resolved') ->> 'ok') $q$, v_case),
    ARRAY['true'], 'approval: resolution succeeds after approval');
END
$approval$;

-- ---------------------------------------------------------------------------
-- 3. ORDERED JOURNEY PROGRESSION
-- ---------------------------------------------------------------------------
DO $ordered$
DECLARE
  v_case uuid := current_setting('tests.case_a3')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
BEGIN
  PERFORM tests.set_user(v_owner);

  PERFORM tests.assert_raises(
    format('SELECT support_case_advance_stage(%L, ''investigate'', false)', v_case),
    '22023', 'order: cannot complete a pending step');
  PERFORM tests.assert_raises(
    format('SELECT support_case_advance_stage(%L, ''confirm'', true)', v_case),
    '22023', 'order: approval cannot skip ahead');

  PERFORM support_case_advance_stage(v_case, 'triage', false);
  PERFORM tests.assert_eq(
    format($q$ SELECT (status = 'active')::text FROM support_case_steps
      WHERE case_id = %L AND stage_key = 'investigate' $q$, v_case),
    ARRAY['true'], 'order: investigate becomes active after triage');

  PERFORM tests.assert_raises(
    format('SELECT support_case_advance_stage(%L, ''confirm'', true)', v_case),
    '22023', 'order: still cannot skip the active step');

  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_advance_stage(%L, 'investigate', false) ->> 'ok') $q$, v_case),
    ARRAY['true'], 'order: active step can be completed');
  PERFORM tests.assert_eq(
    format($q$ SELECT (status = 'active')::text FROM support_case_steps
      WHERE case_id = %L AND stage_key = 'resolve' $q$, v_case),
    ARRAY['true'], 'order: resolve becomes active next');
END
$ordered$;

-- ---------------------------------------------------------------------------
-- 4. CONFIG KEY CONTRACT
-- ---------------------------------------------------------------------------
DO $config$
DECLARE
  v_biz uuid := current_setting('tests.biz_a')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
BEGIN
  PERFORM tests.set_user(v_owner);
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_upsert_status(%L, 'p1_status', 'P1 status', 99, 'open', false, false) ->> 'ok') $q$, v_biz),
    ARRAY['true'], 'config: custom status created');

  PERFORM tests.assert_eq(
    format($q$
      SELECT bool_and((s ? 'key') AND (s ->> 'key') = (s ->> 'status_key'))::text
      FROM jsonb_array_elements(support_case_config(%L) -> 'statuses') s
    $q$, v_biz),
    ARRAY['true'], 'config: every status exposes key');

  PERFORM tests.assert_eq(
    format($q$
      SELECT bool_and((p ? 'key') AND (p ->> 'key') = (p ->> 'priority_key'))::text
      FROM jsonb_array_elements(support_case_config(%L) -> 'priorities') p
    $q$, v_biz),
    ARRAY['true'], 'config: every priority exposes key');

  PERFORM tests.assert_eq(
    format($q$
      SELECT (s ->> 'key') FROM jsonb_array_elements(support_case_config(%L) -> 'statuses') s
      WHERE s ->> 'status_key' = 'p1_status'
    $q$, v_biz),
    ARRAY['p1_status'], 'config: the custom status key is usable');

  PERFORM tests.assert_eq(
    format($q$ SELECT (support_delete_status(%L, 'p1_status') ->> 'ok') $q$, v_biz),
    ARRAY['true'], 'config: deleting by the exposed key works');
END
$config$;

-- ---------------------------------------------------------------------------
-- 5. CUSTOM PRIORITY MAPS TO A VALID TASK PRIORITY
-- ---------------------------------------------------------------------------
DO $priority$
DECLARE
  v_case uuid := current_setting('tests.case_a4')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
BEGIN
  PERFORM tests.set_user(v_owner);
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_case_create_task(%L, 'Critical follow-up') ->> 'ok') $q$, v_case),
    ARRAY['true'], 'priority: task creation succeeds for a custom priority');
  PERFORM tests.assert_eq(
    format($q$ SELECT t.priority FROM tasks t JOIN tickets k ON k.task_id = t.id WHERE k.id = %L $q$, v_case),
    ARRAY['urgent'], 'priority: critical maps to urgent');
END
$priority$;

-- ---------------------------------------------------------------------------
-- 6. PROPOSAL APPLICATION IS IDEMPOTENT (concurrency is the .sh test)
-- ---------------------------------------------------------------------------
DO $idempotent$
DECLARE
  v_case uuid := current_setting('tests.case_a1')::uuid;
  v_sg uuid := current_setting('tests.suggestion_id')::uuid;
  v_owner uuid := current_setting('tests.owner_a')::uuid;
BEGIN
  PERFORM tests.set_user(v_owner);
  PERFORM tests.assert_eq(
    format($q$ SELECT (support_apply_suggestion(%L) ->> 'ok') $q$, v_sg),
    ARRAY['true'], 'proposal: first application succeeds');
  PERFORM tests.assert_eq(
    format($q$ SELECT count(*)::text FROM ticket_replies
      WHERE ticket_id = %L AND content = 'P1 idempotent note' $q$, v_case),
    ARRAY['1'], 'proposal: exactly one reply was written');
  PERFORM tests.assert_eq(
    format($q$ SELECT (first_response_at IS NULL)::text FROM tickets WHERE id = %L $q$, v_case),
    ARRAY['true'], 'proposal: an internal note is not a first response');

  PERFORM tests.assert_eq(
    format($q$ SELECT (support_apply_suggestion(%L) ->> 'already_applied') $q$, v_sg),
    ARRAY['true'], 'proposal: second application is idempotent');
  PERFORM tests.assert_eq(
    format($q$ SELECT count(*)::text FROM ticket_replies
      WHERE ticket_id = %L AND content = 'P1 idempotent note' $q$, v_case),
    ARRAY['1'], 'proposal: no duplicate reply');
END
$idempotent$;

-- ---------------------------------------------------------------------------
-- 7. SERVICE-ROLE AUTHORIZATION CONTRACT
-- ---------------------------------------------------------------------------
-- service_role has EXECUTE on every support function, but the public RPCs are
-- user-context APIs. With a user JWT the membership guard passes; without one
-- auth.uid() is NULL and the guard raises 42501. There is no internal support
-- caller today; if one is added it needs an explicit authorized path.
SET LOCAL ROLE service_role;

SELECT set_config('request.jwt.claims',
  json_build_object('sub', current_setting('tests.owner_a'), 'role', 'authenticated')::text, true);

DO $service_with_jwt$
DECLARE
  v_biz uuid := current_setting('tests.biz_a')::uuid;
  v_count int;
BEGIN
  SELECT jsonb_array_length(support_case_board(v_biz) -> 'cases') INTO v_count;
  IF v_count < 1 THEN
    RAISE EXCEPTION 'TEST FAIL: service_role with a user JWT could not read the board';
  END IF;
  RAISE NOTICE 'ok: service_role with a user JWT can read the board';
END
$service_with_jwt$;

SELECT set_config('request.jwt.claims', '', true);

DO $service_without_jwt$
DECLARE
  v_biz uuid := current_setting('tests.biz_a')::uuid;
BEGIN
  BEGIN
    PERFORM support_case_board(v_biz);
    RAISE EXCEPTION 'TEST FAIL: service_role without a JWT was allowed';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok: service_role without a JWT is denied by the membership guard';
  END;
END
$service_without_jwt$;

RESET ROLE;

ROLLBACK;

\echo 'SUPPORT P1 REMEDIATION SUITE: ALL CHECKS PASSED'
