-- Validate private chat presence topics before converting their channel ID.
-- A loose 36-character UUID pattern can admit malformed values and raise
-- during UUID conversion. Fail closed for every non-canonical topic.
DO $_$
BEGIN
  IF EXISTS (
    SELECT 1
      FROM pg_namespace n
      JOIN pg_class c ON c.relnamespace = n.oid
     WHERE n.nspname = 'realtime'
       AND c.relname = 'messages'
  ) THEN
    EXECUTE $policy$
      DROP POLICY IF EXISTS chat_presence_realtime_select ON realtime.messages
    $policy$;
    EXECUTE $policy$
      CREATE POLICY chat_presence_realtime_select
        ON realtime.messages
        FOR SELECT TO authenticated
        USING (
          realtime.messages.extension = 'presence'
          AND CASE
            WHEN realtime.topic() ~ '^chat-presence:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
            THEN public.can_access_channel(split_part(realtime.topic(), ':', 2)::uuid)
            ELSE false
          END
        )
    $policy$;
    EXECUTE $policy$
      DROP POLICY IF EXISTS chat_presence_realtime_insert ON realtime.messages
    $policy$;
    EXECUTE $policy$
      CREATE POLICY chat_presence_realtime_insert
        ON realtime.messages
        FOR INSERT TO authenticated
        WITH CHECK (
          realtime.messages.extension = 'presence'
          AND CASE
            WHEN realtime.topic() ~ '^chat-presence:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
            THEN public.can_access_channel(split_part(realtime.topic(), ':', 2)::uuid)
            ELSE false
          END
        )
    $policy$;
  END IF;
END
$_$;
