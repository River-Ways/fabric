-- Chat RPC and RLS must resolve the caller's membership inside the
-- requested channel business; they must not select an arbitrary staff row.
BEGIN;

DO $chat_scope$
DECLARE
  v_def text;
  v_policy text;
  v_count bigint;
  v_secdef boolean;
  v_config text;
BEGIN
  SELECT pg_get_functiondef('public.get_my_channels(uuid)'::regprocedure)
    INTO v_def;
  IF v_def NOT LIKE '%p_business_id%'
     OR v_def NOT LIKE '%auth.uid()%'
     OR v_def NOT LIKE '%v_membership_count <> 1%' THEN
    RAISE EXCEPTION 'TEST FAIL: business-scoped get_my_channels does not validate one active caller membership';
  END IF;

  SELECT pg_get_functiondef('public.get_my_channels()'::regprocedure)
    INTO v_def;
  IF v_def NOT LIKE '%s.user_id = auth.uid()%'
     OR v_def NOT LIKE '%s.business_id = c.business_id%'
     OR v_def LIKE '%SELECT id FROM staff WHERE user_id = auth.uid()%' THEN
    RAISE EXCEPTION 'TEST FAIL: no-argument get_my_channels retains an ambiguous scalar staff resolver';
  END IF;

  FOREACH v_policy IN ARRAY ARRAY['Channel members join', 'messages_insert', 'messages_update_own', 'messages_delete', 'message_reactions_insert', 'Channel reads own', 'Channels update']
  LOOP
    SELECT count(*) INTO v_count
    FROM pg_policies
    WHERE schemaname = 'public'
      AND policyname = v_policy;
    IF v_count <> 1 THEN
      RAISE EXCEPTION 'TEST FAIL: expected exactly one % policy, found %', v_policy, v_count;
    END IF;
  END LOOP;

  SELECT with_check INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'channel_members'
    AND policyname = 'Channel members join';
  IF v_policy NOT LIKE '%auth.uid()%'
     OR v_policy NOT LIKE '%s.business_id = c.business_id%'
     OR v_policy NOT LIKE '%c.type = ''public''%' THEN
    RAISE EXCEPTION 'TEST FAIL: channel join policy does not bind self membership to public channel business';
  END IF;

  SELECT with_check INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'messages'
    AND policyname = 'messages_insert';
  IF v_policy NOT LIKE '%messages.sender_id%'
     OR v_policy NOT LIKE '%s.business_id = c.business_id%'
     OR v_policy NOT LIKE '%can_access_channel%' THEN
    RAISE EXCEPTION 'TEST FAIL: message insert policy is not membership-bound';
  END IF;

  SELECT with_check INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'message_reactions'
    AND policyname = 'message_reactions_insert';
  IF v_policy NOT LIKE '%message_reactions.staff_id%'
     OR v_policy NOT LIKE '%s.business_id = c.business_id%'
     OR v_policy NOT LIKE '%can_react_to_message%' THEN
    RAISE EXCEPTION 'TEST FAIL: reaction insert policy is not business-scoped';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'channel_members'
      AND policyname IN ('Members can join as themselves', 'Channel creators can add members')
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: legacy channel-member insertion policies remain active';
  END IF;

  SELECT prosecdef, COALESCE(array_to_string(proconfig, ','), '')
    INTO v_secdef, v_config
  FROM pg_proc
  WHERE oid = 'public.join_channel(uuid)'::regprocedure;
  IF v_secdef IS NOT TRUE OR v_config NOT LIKE '%search_path=""%' THEN
    RAISE EXCEPTION 'TEST FAIL: join_channel must be SECURITY DEFINER with an empty search_path';
  END IF;

  SELECT prosecdef, COALESCE(array_to_string(proconfig, ','), '')
    INTO v_secdef, v_config
  FROM pg_proc
  WHERE oid = 'public.leave_channel(uuid)'::regprocedure;
  IF v_secdef IS NOT TRUE OR v_config NOT LIKE '%search_path=""%' THEN
    RAISE EXCEPTION 'TEST FAIL: leave_channel must be SECURITY DEFINER with an empty search_path';
  END IF;

  SELECT prosecdef, COALESCE(array_to_string(proconfig, ','), '')
    INTO v_secdef, v_config
  FROM pg_proc
  WHERE oid = 'public.create_direct_channel(uuid)'::regprocedure;
  IF v_secdef IS NOT TRUE OR v_config NOT LIKE '%search_path=""%' THEN
    RAISE EXCEPTION 'TEST FAIL: create_direct_channel must be SECURITY DEFINER with an empty search_path';
  END IF;

  IF has_function_privilege('anon', 'public.get_my_channels(uuid)'::regprocedure, 'EXECUTE')
     OR has_function_privilege('anon', 'public.join_channel(uuid)'::regprocedure, 'EXECUTE')
     OR has_function_privilege('anon', 'public.leave_channel(uuid)'::regprocedure, 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_direct_channel(uuid)'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous role can execute a chat membership RPC';
  END IF;

  SELECT pg_get_functiondef('public.record_audit(uuid,uuid,text,text,uuid,jsonb,jsonb)'::regprocedure)
    INTO v_def;
  IF v_def NOT LIKE '%p_user_id IS DISTINCT FROM auth.uid()%'
     OR v_def NOT LIKE '%p_business_id%'
     OR v_def NOT LIKE '%s.business_id = p_business_id%' THEN
    RAISE EXCEPTION 'TEST FAIL: audit RPC does not bind actor identity and business to the caller';
  END IF;

  IF has_function_privilege('anon', 'public.record_audit(uuid,uuid,text,text,uuid,jsonb,jsonb)'::regprocedure, 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.record_audit(uuid,uuid,text,text,uuid,jsonb,jsonb)'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: audit RPC execute grants are not authenticated-only';
  END IF;

  RAISE NOTICE 'ok: chat RPCs and write policies are scoped to the authenticated user's business membership';
END
$chat_scope$;

ROLLBACK;
