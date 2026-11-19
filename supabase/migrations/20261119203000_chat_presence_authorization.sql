-- Private chat presence is visible only to authenticated members of that channel.
-- Do not use a public topic or expose presence to all staff in a business.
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
          AND realtime.topic() ~ '^chat-presence:[0-9a-fA-F-]{36}$'
          AND public.can_access_channel(split_part(realtime.topic(), ':', 2)::uuid)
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
          AND realtime.topic() ~ '^chat-presence:[0-9a-fA-F-]{36}$'
          AND public.can_access_channel(split_part(realtime.topic(), ':', 2)::uuid)
        )
    $policy$;
  END IF;
END
$_$;
