-- Live Chat agent messages must be authored by the caller and belong to
-- both the caller's active business and the target conversation's business.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('b1100000-0000-0000-0000-000000000001', 'chat-agent-a@example.test'),
  ('b1100000-0000-0000-0000-000000000002', 'chat-agent-b@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('b1200000-0000-0000-0000-000000000001', 'Chat org A'),
  ('b1200000-0000-0000-0000-000000000002', 'Chat org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('b1300000-0000-0000-0000-000000000001', 'Chat business A', 'b1200000-0000-0000-0000-000000000001'),
  ('b1300000-0000-0000-0000-000000000002', 'Chat business B', 'b1200000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, is_active, active)
VALUES
  ('b1400000-0000-0000-0000-000000000001', 'b1300000-0000-0000-0000-000000000001', 'b1100000-0000-0000-0000-000000000001', 'chat-agent-a@example.test', 'Agent A', 'Agent A', 'manager', 'manager', true, true),
  ('b1400000-0000-0000-0000-000000000002', 'b1300000-0000-0000-0000-000000000002', 'b1100000-0000-0000-0000-000000000002', 'chat-agent-b@example.test', 'Agent B', 'Agent B', 'manager', 'manager', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.chat_conversations (id, business_id, client_name, status)
VALUES
  ('b1500000-0000-0000-0000-000000000001', 'b1300000-0000-0000-0000-000000000001', 'Client A', 'open'),
  ('b1500000-0000-0000-0000-000000000002', 'b1300000-0000-0000-0000-000000000002', 'Client B', 'open')
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"b1100000-0000-0000-0000-000000000001","role":"authenticated"}', false);

-- Correct caller, business and conversation succeed.
INSERT INTO public.chat_messages (business_id, conversation_id, sender_type, sender_id, sender_name, message)
VALUES ('b1300000-0000-0000-0000-000000000001', 'b1500000-0000-0000-0000-000000000001', 'agent', 'b1400000-0000-0000-0000-000000000001', 'Agent A', 'Hello from A');

-- The caller cannot place a message into another business' conversation.
DO $foreign_conversation$
BEGIN
  BEGIN
    INSERT INTO public.chat_messages (business_id, conversation_id, sender_type, sender_id, sender_name, message)
    VALUES ('b1300000-0000-0000-0000-000000000001', 'b1500000-0000-0000-0000-000000000002', 'agent', 'b1400000-0000-0000-0000-000000000001', 'Agent A', 'Cross-business attempt');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business conversation message denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: cross-business conversation message accepted';
END
$foreign_conversation$;

-- The caller cannot write under another business id.
DO $foreign_business$
BEGIN
  BEGIN
    INSERT INTO public.chat_messages (business_id, conversation_id, sender_type, sender_id, sender_name, message)
    VALUES ('b1300000-0000-0000-0000-000000000002', 'b1500000-0000-0000-0000-000000000002', 'agent', 'b1400000-0000-0000-0000-000000000001', 'Agent A', 'Foreign business attempt');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: foreign business message denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: foreign business message accepted';
END
$foreign_business$;

-- The caller cannot impersonate a different staff member.
DO $forged_sender$
BEGIN
  BEGIN
    INSERT INTO public.chat_messages (business_id, conversation_id, sender_type, sender_id, sender_name, message)
    VALUES ('b1300000-0000-0000-0000-000000000001', 'b1500000-0000-0000-0000-000000000001', 'agent', 'b1400000-0000-0000-0000-000000000002', 'Agent B', 'Forged sender attempt');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: forged chat sender denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: forged chat sender accepted';
END
$forged_sender$;

RESET ROLE;
DO $persisted$
BEGIN
  IF (SELECT count(*) FROM public.chat_messages WHERE id IS NOT NULL AND message='Hello from A') <> 1 THEN
    RAISE EXCEPTION 'FAIL: valid agent message did not persist';
  END IF;
  IF (SELECT count(*) FROM public.chat_messages WHERE message IN ('Cross-business attempt','Foreign business attempt','Forged sender attempt')) <> 0 THEN
    RAISE EXCEPTION 'FAIL: rejected chat message persisted';
  END IF;
  IF (SELECT last_message FROM public.chat_conversations WHERE id='b1500000-0000-0000-0000-000000000001') <> 'Hello from A' THEN
    RAISE EXCEPTION 'FAIL: chat conversation preview was not updated';
  END IF;
  RAISE NOTICE 'PASS: live chat tenant, sender and persisted preview boundaries';
END
$persisted$;

ROLLBACK;
