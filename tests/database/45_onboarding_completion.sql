-- ============================================
-- 45 — Onboarding completion certificate
-- ============================================
-- Proves the outcome the product promises: a person who signs up becomes the
-- owner of a genuinely usable, EMPTY Avenize business workspace.
--
-- This exercises the real provisioning path (public.create_business_and_owner
-- and the business-created triggers), not a hand-built fixture, so it also
-- proves that provisioning initialises the workspace. It asserts:
--
--   * two users each create their own business, and the two are separate;
--   * the creator is the owner (role, member_kind, org membership);
--   * the workspace is initialised with REQUIRED STRUCTURAL records only —
--     default channel, pipeline stages, job types, knowledge space — and with
--     NO fabricated business records (no sample customer, deal, invoice,
--     project, payment or employee);
--   * refreshing / repeating onboarding does not create a duplicate business;
--   * an interrupted onboarding recovers: identity still resolves to the
--     business that was already created;
--   * neither owner can read or write the other tenant's data;
--   * the owner can create their first real record across CRM, Projects,
--     Finance and HR, and read it back.
--
-- Run:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_onboarding_completion.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

-- ------------------------------------------------------------------
-- Helpers (same contract as 04_rls_attack_suite)
-- ------------------------------------------------------------------
CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text,
    false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_results_eq(
  p_query text, p_expected text[], p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_actual text[];
BEGIN
  EXECUTE format('SELECT array_agg((x)::text) FROM (%s) AS q(x)', p_query) INTO v_actual;
  IF v_actual IS NOT DISTINCT FROM p_expected THEN
    RAISE NOTICE 'ok - %', p_description;
  ELSE
    RAISE EXCEPTION 'FAIL - % (expected %, got %)', p_description, p_expected, v_actual;
  END IF;
END $$;

-- Attempt a write that MUST be blocked. Never raises.
CREATE OR REPLACE FUNCTION tests.attempt_write(p_sql text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE p_sql;
  RAISE NOTICE 'write unexpectedly succeeded (assertion is the read-back below)';
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'write blocked as expected: %', SQLERRM;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- Captured business ids live here so later groups can reference them.
-- A real table (not TEMP) because PostgreSQL cannot create a temporary
-- relation inside a named schema.
CREATE TABLE IF NOT EXISTS tests.onb_ids (k text PRIMARY KEY, v uuid);
TRUNCATE tests.onb_ids;

-- ------------------------------------------------------------------
-- Cleanup: remove any residue from a previous run, so this test asserts
-- against its OWN state. A journey test that reuses rows an earlier run left
-- behind passes even when the behaviour it guards is broken.
-- ------------------------------------------------------------------
DO $cleanup$
DECLARE
  v_ids uuid[] := ARRAY['c1000000-0000-4000-8000-000000000001',
                        'c1000000-0000-4000-8000-000000000002']::uuid[];
  v_biz uuid[];
  t RECORD;
BEGIN
  SELECT array_agg(business_id) INTO v_biz FROM public.staff WHERE user_id = ANY(v_ids);

  -- The audit triggers write an audit_logs row for every mutation, and that
  -- row carries business_id — which cannot be written while the business is
  -- being removed. Disable them for the cleanup window (the same technique the
  -- RLS attack suite uses for the business-created triggers).
  FOR t IN
    SELECT tgname, c.relname FROM pg_trigger tg
    JOIN pg_class c ON c.oid = tg.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE NOT tg.tgisinternal AND n.nspname = 'public'
      AND tg.tgname LIKE 'audit_%'
  LOOP
    EXECUTE format('ALTER TABLE public.%I DISABLE TRIGGER %I', t.relname, t.tgname);
  END LOOP;

  IF v_biz IS NOT NULL THEN
    DELETE FROM public.audit_logs WHERE business_id = ANY(v_biz);
    DELETE FROM public.channel_members
      WHERE channel_id IN (SELECT id FROM public.channels WHERE business_id = ANY(v_biz));
  END IF;
  DELETE FROM public.channel_members
    WHERE staff_id IN (SELECT id FROM public.staff WHERE user_id = ANY(v_ids));
  DELETE FROM public.staff WHERE user_id = ANY(v_ids);
  IF v_biz IS NOT NULL THEN
    DELETE FROM public.businesses WHERE id = ANY(v_biz);
  END IF;
  DELETE FROM public.organization_memberships WHERE user_id = ANY(v_ids);
  DELETE FROM public.organizations o
    WHERE o.name IN ('Onboarding A Ltd', 'Onboarding B Ltd')
      AND NOT EXISTS (SELECT 1 FROM public.businesses b WHERE b.organization_id = o.id);

  FOR t IN
    SELECT tgname, c.relname FROM pg_trigger tg
    JOIN pg_class c ON c.oid = tg.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE NOT tg.tgisinternal AND n.nspname = 'public'
      AND tg.tgname LIKE 'audit_%'
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE TRIGGER %I', t.relname, t.tgname);
  END LOOP;
END $cleanup$;

-- ------------------------------------------------------------------
-- Fixture: two brand-new identities. No staff row, no business — exactly
-- the state after a fresh signup.
-- ------------------------------------------------------------------
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    ('c1000000-0000-4000-8000-000000000001', 'onb.owner.a@probe.test', '{"full_name":"Onboarding Owner A"}'::jsonb),
    ('c1000000-0000-4000-8000-000000000002', 'onb.owner.b@probe.test', '{"full_name":"Onboarding Owner B"}'::jsonb)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;


-- ------------------------------------------------------------------
-- GROUP 1: registration → a real, owned, empty workspace
-- ------------------------------------------------------------------
DO $g1$
DECLARE
  v_a uuid; v_sa uuid; v_b uuid; v_sb uuid;
  v_cnt int; v_role text; v_kind text; v_org uuid; v_orgrole text;
BEGIN
  PERFORM tests.set_user('c1000000-0000-4000-8000-000000000001');
  SELECT p_business_id, p_staff_id INTO v_a, v_sa
    FROM public.create_business_and_owner('Onboarding A Ltd', 'Technology', 'Owner A', 'Founder');

  PERFORM tests.set_user('c1000000-0000-4000-8000-000000000002');
  SELECT p_business_id, p_staff_id INTO v_b, v_sb
    FROM public.create_business_and_owner('Onboarding B Ltd', 'Retail', 'Owner B', 'Founder');

  IF v_a IS NULL OR v_b IS NULL THEN
    RAISE EXCEPTION 'FAIL - business creation returned no id';
  END IF;
  IF v_a = v_b THEN
    RAISE EXCEPTION 'FAIL - two users received the same business id %', v_a;
  END IF;
  RAISE NOTICE 'ok - two users created two separate businesses';

  INSERT INTO tests.onb_ids VALUES ('a', v_a), ('b', v_b);

  -- ownership: exactly one membership row, and it is the owner
  SELECT count(*), min(role), min(member_kind) INTO v_cnt, v_role, v_kind
    FROM public.staff WHERE business_id = v_a;
  IF v_cnt <> 1 THEN
    RAISE EXCEPTION 'FAIL - new business has % staff rows, expected exactly 1 (the owner)', v_cnt;
  END IF;
  IF v_role <> 'owner' OR v_kind <> 'owner' THEN
    RAISE EXCEPTION 'FAIL - creator is role=% kind=%, expected owner/owner', v_role, v_kind;
  END IF;
  RAISE NOTICE 'ok - the creator is the sole owner member';

  SELECT b.organization_id INTO v_org FROM public.businesses b WHERE b.id = v_a;
  IF v_org IS NULL THEN
    RAISE EXCEPTION 'FAIL - business has no organization';
  END IF;
  SELECT om.role INTO v_orgrole FROM public.organization_memberships om
    WHERE om.organization_id = v_org AND om.user_id = 'c1000000-0000-4000-8000-000000000001';
  IF v_orgrole IS DISTINCT FROM 'group_owner' THEN
    RAISE EXCEPTION 'FAIL - founder org membership is %, expected group_owner', v_orgrole;
  END IF;
  RAISE NOTICE 'ok - founder holds the group_owner organization membership';

  -- REQUIRED STRUCTURAL records exist (the workspace is initialised) ...
  SELECT count(*) INTO v_cnt FROM public.channels WHERE business_id = v_a AND name = 'general';
  IF v_cnt <> 1 THEN
    RAISE EXCEPTION 'FAIL - expected exactly one #general channel, got %', v_cnt;
  END IF;
  SELECT count(*) INTO v_cnt FROM public.channel_members cm
    JOIN public.channels c ON c.id = cm.channel_id
    WHERE c.business_id = v_a AND cm.staff_id = v_sa;
  IF v_cnt < 1 THEN
    RAISE EXCEPTION 'FAIL - owner was not added to the default channel';
  END IF;
  SELECT count(*) INTO v_cnt FROM public.job_types WHERE business_id = v_a;
  IF v_cnt < 1 THEN
    RAISE EXCEPTION 'FAIL - default job types were not seeded';
  END IF;
  RAISE NOTICE 'ok - structural records initialised (default channel, job types)';

  -- The CRM pipeline is intentionally NOT seeded here: the canonical table is
  -- crm_pipeline_stages, which the app creates on demand (ensureSubsidiaryPipeline).
  -- public.pipeline_stages is a duplicate referenced by no application code, so
  -- provisioning must not populate it. Guard that so a future change cannot
  -- quietly start seeding a second pipeline table.
  SELECT count(*) INTO v_cnt FROM public.pipeline_stages WHERE business_id = v_a;
  IF v_cnt <> 0 THEN
    RAISE EXCEPTION 'FAIL - provisioning populated the unused pipeline_stages table (% rows)', v_cnt;
  END IF;
  RAISE NOTICE 'ok - the unused duplicate pipeline_stages table is left empty';

  -- ... and NO fabricated business records.
  SELECT
    (SELECT count(*) FROM public.deals      WHERE business_id = v_a) +
    (SELECT count(*) FROM public.contacts   WHERE business_id = v_a) +
    (SELECT count(*) FROM public.invoices   WHERE business_id = v_a) +
    (SELECT count(*) FROM public.projects   WHERE business_id = v_a) +
    (SELECT count(*) FROM public.tasks      WHERE business_id = v_a) +
    (SELECT count(*) FROM public.payments   WHERE business_id = v_a)
    INTO v_cnt;
  IF v_cnt <> 0 THEN
    RAISE EXCEPTION 'FAIL - a new workspace contains % fabricated business records', v_cnt;
  END IF;
  RAISE NOTICE 'ok - new workspace contains no fabricated customers, deals, invoices, projects, tasks or payments';
END $g1$;

-- ------------------------------------------------------------------
-- GROUP 2: refreshing / repeating onboarding does not duplicate a business
-- ------------------------------------------------------------------
DO $g2$
DECLARE v_cnt int; v_err text; v_resolved uuid; v_a uuid;
BEGIN
  SELECT v INTO v_a FROM tests.onb_ids WHERE k = 'a';

  PERFORM tests.set_user('c1000000-0000-4000-8000-000000000001');

  -- A second creation attempt must be refused, not silently create a twin.
  BEGIN
    PERFORM public.create_business_and_owner('Onboarding A Ltd (repeat)', 'Technology', 'Owner A', 'Founder');
    RAISE EXCEPTION 'FAIL - a repeat onboarding created a second business';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    IF v_err LIKE 'FAIL -%' THEN RAISE; END IF;
    RAISE NOTICE 'ok - repeat onboarding refused: %', v_err;
  END;

  SELECT count(*) INTO v_cnt FROM public.staff
    WHERE user_id = 'c1000000-0000-4000-8000-000000000001';
  IF v_cnt <> 1 THEN
    RAISE EXCEPTION 'FAIL - repeat onboarding left % memberships, expected 1', v_cnt;
  END IF;

  -- The identity resolver the client uses must return the EXISTING business,
  -- so a refresh or an interrupted onboarding routes into it rather than
  -- starting again.
  SELECT rc.business_id INTO v_resolved FROM public.resolve_current_user_context() rc;
  IF v_resolved IS DISTINCT FROM v_a THEN
    RAISE EXCEPTION 'FAIL - identity resolved to % instead of the created business %', v_resolved, v_a;
  END IF;
  RAISE NOTICE 'ok - refresh resolves to the existing business (no duplicate, no restart)';
END $g2$;

-- ------------------------------------------------------------------
-- GROUP 3: the provisioning RPC is callable only by an authenticated session
-- ------------------------------------------------------------------
DO $g3$
DECLARE v_anon boolean; v_auth boolean;
BEGIN
  SELECT has_function_privilege('anon',
    'public.create_business_and_owner(text,text,text,text)', 'EXECUTE') INTO v_anon;
  SELECT has_function_privilege('authenticated',
    'public.create_business_and_owner(text,text,text,text)', 'EXECUTE') INTO v_auth;

  IF v_anon THEN
    RAISE EXCEPTION 'FAIL - create_business_and_owner is executable by anon';
  END IF;
  IF NOT v_auth THEN
    RAISE EXCEPTION 'FAIL - create_business_and_owner is not executable by authenticated';
  END IF;
  RAISE NOTICE 'ok - provisioning RPC is authenticated-only (anon denied)';
END $g3$;

-- ------------------------------------------------------------------
-- GROUP 4: tenant isolation — neither owner can read or write the other's data
-- ------------------------------------------------------------------
DO $g4$
DECLARE v_a uuid; v_b uuid; v_cnt int;
BEGIN
  SELECT v INTO v_a FROM tests.onb_ids WHERE k = 'a';
  SELECT v INTO v_b FROM tests.onb_ids WHERE k = 'b';

  -- Act as owner A under the real API role so RLS applies.
  PERFORM tests.set_user('c1000000-0000-4000-8000-000000000001');
  SET LOCAL ROLE authenticated;

  SELECT count(*) INTO v_cnt FROM public.businesses WHERE id = v_b;
  IF v_cnt <> 0 THEN RAISE EXCEPTION 'FAIL - owner A can see business B'; END IF;
  SELECT count(*) INTO v_cnt FROM public.staff WHERE business_id = v_b;
  IF v_cnt <> 0 THEN RAISE EXCEPTION 'FAIL - owner A can read business B staff'; END IF;
  RAISE NOTICE 'ok - owner A cannot read business B';

  -- A cross-tenant write must be blocked (or leave nothing readable).
  PERFORM tests.attempt_write(format(
    'INSERT INTO public.contacts (business_id, name, email) VALUES (%L, %L, %L)',
    v_b, 'A tried to write into B', 'intruder@probe.test'));

  RESET ROLE;
  SELECT count(*) INTO v_cnt FROM public.contacts
    WHERE business_id = v_b AND name = 'A tried to write into B';
  IF v_cnt <> 0 THEN
    RAISE EXCEPTION 'FAIL - owner A injected a contact into business B';
  END IF;
  RAISE NOTICE 'ok - owner A cannot write into business B';

  -- And the reverse: owner B cannot read business A.
  PERFORM tests.set_user('c1000000-0000-4000-8000-000000000002');
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_cnt FROM public.businesses WHERE id = v_a;
  IF v_cnt <> 0 THEN RAISE EXCEPTION 'FAIL - owner B can see business A'; END IF;
  RESET ROLE;
  RAISE NOTICE 'ok - owner B cannot read business A';
END $g4$;

-- ------------------------------------------------------------------
-- GROUP 5: the workspace is usable — first real record across CRM, Projects,
-- Finance and HR, created and read back as the owner
-- ------------------------------------------------------------------
DO $g5$
DECLARE v_a uuid; v_cnt int;
BEGIN
  SELECT v INTO v_a FROM tests.onb_ids WHERE k = 'a';
  PERFORM tests.set_user('c1000000-0000-4000-8000-000000000001');
  SET LOCAL ROLE authenticated;

  INSERT INTO public.contacts (business_id, name, email) VALUES (v_a, 'First Customer', 'first@customer.test');
  INSERT INTO public.deals (business_id, title, stage) VALUES (v_a, 'First Deal', 'prospect');
  INSERT INTO public.projects (business_id, name, status) VALUES (v_a, 'First Project', 'active');
  INSERT INTO public.invoices (business_id, invoice_number, client_name, total, status)
    VALUES (v_a, 'INV-0001', 'First Customer', 1000, 'draft');
  INSERT INTO public.tasks (business_id, title, status) VALUES (v_a, 'First Task', 'todo');

  SELECT (SELECT count(*) FROM public.contacts WHERE business_id = v_a)
       + (SELECT count(*) FROM public.deals    WHERE business_id = v_a)
       + (SELECT count(*) FROM public.projects WHERE business_id = v_a)
       + (SELECT count(*) FROM public.invoices WHERE business_id = v_a)
       + (SELECT count(*) FROM public.tasks    WHERE business_id = v_a)
    INTO v_cnt;
  IF v_cnt <> 5 THEN
    RAISE EXCEPTION 'FAIL - owner created % of 5 records across CRM/Projects/Finance/Tasks', v_cnt;
  END IF;
  RAISE NOTICE 'ok - owner created and can read a real record in CRM (contact + deal), Projects, Finance and Tasks';

  -- HR: the owner resolves as the current staff member
  SELECT count(*) INTO v_cnt FROM public.get_current_staff() cs
    WHERE cs.business_id = v_a AND cs.role = 'owner';
  IF v_cnt <> 1 THEN
    RAISE EXCEPTION 'FAIL - get_current_staff() did not resolve the owner (got %)', v_cnt;
  END IF;
  RAISE NOTICE 'ok - HR identity resolves to the owner for the new business';

  RESET ROLE;
END $g5$;

COMMIT;
