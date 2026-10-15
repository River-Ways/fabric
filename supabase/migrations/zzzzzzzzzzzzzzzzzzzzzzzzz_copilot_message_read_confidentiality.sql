-- ===========================================================================
-- Copilot conversation confidentiality (the NTF-01 read class, closed again)
-- ===========================================================================
-- `copilot_messages` is a user's private "Ask Avenize" conversation. Each row
-- carries `user_id` (the staff USER who asked) and the answer is grounded in
-- that business's governed data, so the CONTENT can quote financial and people
-- figures a plain colleague has no reason to read.
--
-- The original policy was business-wide:
--
--   CREATE POLICY copilot_messages_business_select ON public.copilot_messages
--     FOR SELECT TO authenticated
--     USING (business_id IN (SELECT business_id FROM public.get_current_staff()));
--
-- so every member of the business could read every colleague's conversation.
-- The client (`AskAvenize.tsx`) already filters `.eq('user_id', staff.user_id)`
-- -- it asks for its own rows, but the boundary was not enforced, so any member
-- could read the whole business's history directly.
--
-- MEASURED before this migration: as a plain `staff` member of the business,
-- `select count(*) from copilot_messages` returned the owner's private row (1).
--
-- Fix: scope SELECT to the caller's own rows. Only the `ask-avenize` edge
-- function writes (service role, which bypasses RLS), and it always stamps the
-- authenticated caller's `user_id`, so no legitimate writer is broken. A future
-- writer that stamps the wrong id produces a row its author cannot see -- it
-- fails closed rather than becoming world-readable inside the tenant.
--
-- Not a shared feed: there is no product reason for one member to read another
-- member's assistant conversation. If a shared history is ever wanted it should
-- be an explicit, separately-scoped surface, not a relaxation of this policy.
-- ===========================================================================

DO $migration$
BEGIN
  IF to_regclass('public.copilot_messages') IS NULL THEN
    RAISE NOTICE 'copilot_messages not present; nothing to confine';
    RETURN;
  END IF;

  ALTER TABLE public.copilot_messages ENABLE ROW LEVEL SECURITY;

  -- Retire every business-wide SELECT policy by name, then re-create the
  -- recipient-scoped one. Idempotent: safe on re-apply.
  DROP POLICY IF EXISTS copilot_messages_business_select ON public.copilot_messages;
  DROP POLICY IF EXISTS copilot_messages_recipient_select ON public.copilot_messages;

  CREATE POLICY copilot_messages_recipient_select ON public.copilot_messages
    FOR SELECT TO authenticated
    USING (user_id = auth.uid());
END
$migration$;

-- ---------------------------------------------------------------------------
-- Self-assert: no business-wide SELECT policy remains on the conversation log.
-- A relaxation here would silently reopen the leak, so fail the migration.
-- ---------------------------------------------------------------------------
DO $assert$
DECLARE
  wide int;
BEGIN
  IF to_regclass('public.copilot_messages') IS NULL THEN
    RETURN;
  END IF;

  SELECT count(*) INTO wide
  FROM pg_policy p
  JOIN pg_class c ON c.oid = p.polrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relname = 'copilot_messages'
    AND p.polcmd IN ('r', '*')
    AND pg_get_expr(p.polqual, p.polrelid) LIKE '%get_current_staff%'
    AND pg_get_expr(p.polqual, p.polrelid) NOT LIKE '%auth.uid%';

  IF wide > 0 THEN
    RAISE EXCEPTION 'copilot_messages still carries a business-wide read policy (% found)', wide;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy p
    JOIN pg_class c ON c.oid = p.polrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'copilot_messages'
      AND p.polname = 'copilot_messages_recipient_select' AND p.polcmd = 'r'
  ) THEN
    RAISE EXCEPTION 'copilot_messages_recipient_select was not created';
  END IF;
END
$assert$;
