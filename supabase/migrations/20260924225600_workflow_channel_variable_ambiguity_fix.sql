-- Workflow runtime hardening: avoid PL/pgSQL variable/column ambiguity
-- in direct-message and document-sharing steps.
DO $$
DECLARE d text;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO d
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='execute_business_workflow';

  d := replace(d, 'doc_id uuid; channel_id uuid;', 'doc_id uuid; v_channel_id uuid;');
  d := replace(d, 'channel_id:=', 'v_channel_id:=');
  d := replace(d, 'channel_id is null', 'v_channel_id is null');
  d := replace(d, 'cm.channel_id=channel_id', 'cm.channel_id=v_channel_id');
  d := replace(d, 'values(channel_id,actor.id', 'values(v_channel_id,actor.id');
  d := replace(d,
    '          channel_id,actor.id,coalesce(cfg->>''message'',''Shared a business document with you.'')',
    '          v_channel_id,actor.id,coalesce(cfg->>''message'',''Shared a business document with you.'')');
  EXECUTE d;
END $$;
