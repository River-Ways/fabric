-- ===========================================================================
-- SUP-01: ticket SLA policy, first-response clock and manual escalation
-- ===========================================================================
-- Uses the existing sla_policies table; no default targets are assumed.
--   1. Ticket policy must belong to the same business and match priority.
--   2. Due timestamps derive from the configured calendar-hour policy.
--   3. Internal notes do not count as first response.
--   4. Customer-visible staff replies set first_response_at.
--   5. Only an owner/admin/manager can escalate after the configured threshold.
--   6. Escalation changes assignee and writes a ticket_activity audit row.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/46_ticket_sla_policy_and_escalation.sql
-- ===========================================================================

BEGIN;
CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_raises(p_stmt text, p_expected_state text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_state text;
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE;
    IF v_state = p_expected_state THEN
      RAISE NOTICE 'ok (SQLSTATE %): %', v_state, p_description;
      RETURN;
    END IF;
    RAISE EXCEPTION 'TEST FAIL: % -- expected SQLSTATE %, got %', p_description, p_expected_state, v_state;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement unexpectedly succeeded', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a9200000-0000-0000-0000-00000000000a', 'sla-owner-a@t.test'),
    ('a9200000-0000-0000-0000-00000000000b', 'sla-owner-b@t.test'),
    ('a9200000-0000-0000-0000-00000000000c', 'sla-staff-a@t.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('a9920000-0000-0000-0000-00000000000a', 'SLA Org A'),
    ('a9920000-0000-0000-0000-00000000000b', 'SLA Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a9120000-1111-1111-1111-111111111111', 'SLA Biz A', 'a9920000-0000-0000-0000-00000000000a'),
    ('a9220000-2222-2222-2222-222222222222', 'SLA Biz B', 'a9920000-0000-0000-0000-00000000000b')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a9200000-0000-0000-0000-00000000000a', 'a9120000-1111-1111-1111-111111111111', 'a9200000-0000-0000-0000-00000000000a', 'SLA Owner A', 'sla-owner-a@t.test', 'owner', 'owner', true, true),
    ('a9200000-0000-0000-0000-00000000000b', 'a9220000-2222-2222-2222-222222222222', 'a9200000-0000-0000-0000-00000000000b', 'SLA Owner B', 'sla-owner-b@t.test', 'owner', 'owner', true, true),
    ('a9200000-0000-0000-0000-00000000000c', 'a9120000-1111-1111-1111-111111111111', 'a9200000-0000-0000-0000-00000000000c', 'SLA Staff A', 'sla-staff-a@t.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.sla_policies (
    id, business_id, name, issue_type, priority, response_time_hours,
    resolution_time_hours, escalation_hours, escalation_to, is_active
  ) VALUES
    ('a9200000-0000-0000-0000-00000000000d', 'a9120000-1111-1111-1111-111111111111',
     'Ticket high SLA A', 'ticket', 'high', 4, 24, 2,
     'a9200000-0000-0000-0000-00000000000c', true),
    ('a9200000-0000-0000-0000-00000000000e', 'a9220000-2222-2222-2222-222222222222',
     'Ticket high SLA B', 'ticket', 'high', 2, 12, 1,
     'a9200000-0000-0000-0000-00000000000b', true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- GROUP 1: matching policy sets due dates; mismatched tenant policy is rejected.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9200000-0000-0000-0000-00000000000a');

INSERT INTO public.tickets (
  id, business_id, subject, description, priority, category, assignee_id,
  sla_policy_id, created_at
) VALUES (
  'a9200000-0000-0000-0000-00000000000f',
  'a9120000-1111-1111-1111-111111111111',
  'SLA first response test', 'SLA test', 'high', 'support',
  'a9200000-0000-0000-0000-00000000000a',
  'a9200000-0000-0000-0000-00000000000d',
  now() - interval '3 hours'
);

-- Internal ticket creation paths also inherit the matching active policy.
INSERT INTO public.tickets (
  id, business_id, subject, description, priority, category, assignee_id, created_at
) VALUES (
  'a9200000-0000-0000-0000-000000000010',
  'a9120000-1111-1111-1111-111111111111',
  'SLA automatic policy selection', 'SLA test', 'high', 'support',
  'a9200000-0000-0000-0000-00000000000a', now()
);

SELECT tests.assert_true(
  (SELECT sla_policy_id = 'a9200000-0000-0000-0000-00000000000d'
          AND first_response_due_at IS NOT NULL
          AND resolution_due_at IS NOT NULL
   FROM public.tickets WHERE id = 'a9200000-0000-0000-0000-000000000010'),
  'ticket creation without explicit policy inherits matching active SLA');

SELECT tests.assert_raises($sql$
  INSERT INTO public.tickets (
    business_id, subject, priority, sla_policy_id
  ) VALUES (
    'a9120000-1111-1111-1111-111111111111',
    'Wrong tenant SLA', 'high', 'a9200000-0000-0000-0000-00000000000e'
  )
$sql$, '42501', 'ticket cannot use another business SLA policy');

SELECT tests.assert_true(
  (SELECT first_response_due_at < now()
          AND resolution_due_at > now()
          AND escalation_due_at < now()
          AND escalation_to = 'a9200000-0000-0000-0000-00000000000c'
   FROM public.tickets WHERE id = 'a9200000-0000-0000-0000-00000000000f'),
  'ticket due dates and escalation target derive from its business policy');

SELECT tests.assert_raises($sql$
  INSERT INTO public.ticket_replies (ticket_id, sender_type, sender_id, sender_name, content, is_internal)
  VALUES ('a9200000-0000-0000-0000-00000000000f', 'staff',
          'a9200000-0000-0000-0000-00000000000b', 'Spoofed teammate', 'forged', false)
$sql$, '42501', 'staff cannot attribute a reply to another teammate');

SELECT tests.assert_raises($sql$
  INSERT INTO public.ticket_replies (ticket_id, sender_type, sender_id, sender_name, content, is_internal)
  VALUES ('a9200000-0000-0000-0000-00000000000f', 'customer',
          'a9200000-0000-0000-0000-00000000000a', 'Customer spoof', 'forged', false)
$sql$, '42501', 'authenticated staff cannot forge a customer reply');

-- GROUP 2: internal notes do not satisfy first response.
INSERT INTO public.ticket_replies (
  ticket_id, sender_type, sender_id, sender_name, content, is_internal
) VALUES (
  'a9200000-0000-0000-0000-00000000000f',
  'staff', 'a9200000-0000-0000-0000-00000000000a',
  'SLA Owner A', 'Internal note only', true
);

SELECT tests.assert_true(
  (SELECT first_response_at IS NULL FROM public.tickets
   WHERE id = 'a9200000-0000-0000-0000-00000000000f'),
  'internal note does not stop first-response clock');

SELECT tests.assert_raises($sql$
  UPDATE public.tickets
  SET created_at = now() - interval '1 day'
  WHERE id = 'a9200000-0000-0000-0000-00000000000f'
$sql$, '42501', 'staff cannot backdate ticket creation time');

SELECT tests.assert_raises($sql$
  UPDATE public.tickets
  SET first_response_at = now() - interval '1 day'
  WHERE id = 'a9200000-0000-0000-0000-00000000000f'
$sql$, '42501', 'staff cannot fabricate or backdate first-response time');

-- GROUP 3: customer-visible staff reply sets first_response_at.
INSERT INTO public.ticket_replies (
  ticket_id, sender_type, sender_id, sender_name, content, is_internal, created_at
) VALUES (
  'a9200000-0000-0000-0000-00000000000f',
  'staff', 'a9200000-0000-0000-0000-00000000000a',
  'Spoofed name', 'Customer-visible response', false, now() - interval '1 day'
);

SELECT tests.assert_true(
  (SELECT first_response_at > now() - interval '1 minute' FROM public.tickets
   WHERE id = 'a9200000-0000-0000-0000-00000000000f'),
  'customer-visible staff reply records a current first-response time');

SELECT tests.assert_true(
  (SELECT sender_name = 'SLA Owner A' AND created_at > now() - interval '1 minute'
   FROM public.ticket_replies
   WHERE ticket_id = 'a9200000-0000-0000-0000-00000000000f'
     AND content = 'Customer-visible response'),
  'staff reply identity and timestamp cannot be spoofed');

-- GROUP 4: ordinary staff can read but cannot change SLA policy.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9200000-0000-0000-0000-00000000000c');
DO $policy$
DECLARE v_count integer;
BEGIN
  UPDATE public.sla_policies
  SET name = 'Unauthorized policy edit'
  WHERE id = 'a9200000-0000-0000-0000-00000000000d';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff modified a business SLA policy';
  END IF;
  RAISE NOTICE 'ok: ordinary staff cannot modify SLA policy';
END $policy$;

-- GROUP 5: a non-manager staff member cannot escalate.
SELECT tests.assert_raises($sql$
  UPDATE public.tickets
  SET assignee_id = 'a9200000-0000-0000-0000-00000000000c', escalated_at = now()
  WHERE id = 'a9200000-0000-0000-0000-00000000000f'
$sql$, '42501', 'ordinary staff cannot perform SLA escalation');

-- GROUP 5: owner escalation is permitted after threshold and is audited.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9200000-0000-0000-0000-00000000000a');
UPDATE public.tickets
SET assignee_id = 'a9200000-0000-0000-0000-00000000000c', escalated_at = now() - interval '1 day'
WHERE id = 'a9200000-0000-0000-0000-00000000000f';

RESET ROLE;
SELECT tests.assert_true(
  (SELECT escalated_at IS NOT NULL
          AND assignee_id = 'a9200000-0000-0000-0000-00000000000c'
   FROM public.tickets WHERE id = 'a9200000-0000-0000-0000-00000000000f'),
  'authorized escalation reassigns ticket and records timestamp');

SELECT tests.assert_true(
  (SELECT count(*) = 1 FROM public.ticket_activity
   WHERE ticket_id = 'a9200000-0000-0000-0000-00000000000f'
     AND action = 'sla_escalated'),
  'escalation writes an activity audit row');

-- GROUP 6: resolution timestamps and actors are server-owned.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9200000-0000-0000-0000-00000000000a');
UPDATE public.tickets
SET status = 'resolved', resolved_at = '2000-01-01T00:00:00Z'
WHERE id = 'a9200000-0000-0000-0000-00000000000f';

SELECT tests.assert_true(
  (SELECT resolved_at > now() - interval '1 minute'
          AND resolved_by = 'a9200000-0000-0000-0000-00000000000a'
   FROM public.tickets WHERE id = 'a9200000-0000-0000-0000-00000000000f'),
  'resolution time and actor are recorded by the database');

UPDATE public.tickets
SET status = 'in_progress', resolved_at = now()
WHERE id = 'a9200000-0000-0000-0000-00000000000f';

RESET ROLE;
SELECT tests.assert_true(
  (SELECT resolved_at IS NULL AND resolved_by IS NULL
   FROM public.tickets WHERE id = 'a9200000-0000-0000-0000-00000000000f'),
  'reopening a ticket clears resolution evidence');

ROLLBACK;
