-- Restore the customer live-chat read path (Phase C).
--
-- `chat_conversations` holds customer contact details (client_name, client_email,
-- client_phone, last_message, unread_count, assigned_to) and had RLS enabled with
-- exactly ONE policy — `chat_conversations_update_manager`, an UPDATE policy.
-- There was no SELECT policy, so RLS is deny-by-default and `LiveChat.tsx`'s
-- `select(...).eq('business_id', ...)` returns nothing for every user: the agent
-- view cannot load. `chat_messages` likewise had INSERT and UPDATE policies but
-- no SELECT and no DELETE.
--
-- Scope choice: read access follows business membership, matching the breadth of
-- the UPDATE policy that was already accepted for this table. Whether a support
-- conversation should instead be readable only by `assigned_to` plus dispatch
-- roles is a product decision, recorded as LC-01 in the gap ledger; this
-- migration restores function without inventing a narrower rule that would lock
-- support staff out of unassigned conversations.
--
-- Idempotent.

-- ---------- chat_conversations: SELECT ----------
DROP POLICY IF EXISTS chat_conversations_select ON public.chat_conversations;
-- Production also carries chat_conversations_select_business, created outside this
-- chain. Both are permissive, so either one alone grants read; leaving both means
-- the closure cannot assert a single authoritative SELECT rule. Drop the stray one.
DROP POLICY IF EXISTS chat_conversations_select_business ON public.chat_conversations;
CREATE POLICY chat_conversations_select ON public.chat_conversations
  FOR SELECT
  USING (public.is_business_member(business_id));

-- ---------- chat_messages: SELECT + DELETE ----------
DROP POLICY IF EXISTS chat_messages_select ON public.chat_messages;
DROP POLICY IF EXISTS chat_messages_select_business ON public.chat_messages;
CREATE POLICY chat_messages_select ON public.chat_messages
  FOR SELECT
  USING (public.is_business_member(business_id));

-- Destructive: dispatch roles of the conversation's business only.
DROP POLICY IF EXISTS chat_messages_delete ON public.chat_messages;
DROP POLICY IF EXISTS chat_messages_delete_manager ON public.chat_messages;
CREATE POLICY chat_messages_delete ON public.chat_messages
  FOR DELETE
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));

-- ---------- verify ----------
DO $verify$
DECLARE
  v_n integer;
BEGIN
  SELECT count(*) INTO v_n FROM pg_policies
   WHERE schemaname = 'public' AND tablename = 'chat_conversations' AND cmd = 'SELECT';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'expected 1 chat_conversations SELECT policy, found %', v_n;
  END IF;

  SELECT count(*) INTO v_n FROM pg_policies
   WHERE schemaname = 'public' AND tablename = 'chat_messages' AND cmd = 'SELECT';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'expected 1 chat_messages SELECT policy, found %', v_n;
  END IF;

  SELECT count(*) INTO v_n FROM pg_policies
   WHERE schemaname = 'public' AND tablename = 'chat_messages' AND cmd = 'DELETE';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'expected 1 chat_messages DELETE policy, found %', v_n;
  END IF;
END
$verify$;
