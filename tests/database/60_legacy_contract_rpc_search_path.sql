-- Legacy production-contract SECURITY DEFINER search_path regression.
DO $verify$
DECLARE
  v_signature text;
  v_missing text;
  v_expected text[] := ARRAY[
    'public.create_lead_request(uuid,text,text,text,uuid,numeric,text,numeric,text,jsonb)',
    'public.create_quote(uuid,text,jsonb,uuid,numeric,numeric,timestamptz,uuid)',
    'public.my_workspace_arrangement()',
    'public.is_platform_admin()',
    'public.builder_dashboard()',
    'public.business_search(text,text[],integer)',
    'public.create_capture(text,text,text,uuid)',
    'public.finalize_recording(text,integer,bigint,uuid,uuid)',
    'public.generate_recording_signed_url(text,integer)',
    'public.increment_capture_view(uuid)',
    'public.send_meeting_chat_guest(uuid,text,text)',
    'public.send_meeting_chat(uuid,text)',
    'public.get_meeting_reports(uuid)',
    'public.generate_meeting_report(uuid,boolean)',
    'public.business_relationships(uuid,text,uuid,integer)'
  ];
BEGIN
  FOREACH v_signature IN ARRAY v_expected LOOP
    IF to_regprocedure(v_signature) IS NULL THEN
      RAISE EXCEPTION 'FAIL: expected legacy SECURITY DEFINER RPC missing: %', v_signature;
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM pg_proc p
      WHERE p.oid = to_regprocedure(v_signature)
        AND p.prosecdef
        AND p.proconfig @> ARRAY['search_path=pg_catalog, public, pg_temp']
    ) THEN
      SELECT v_signature INTO v_missing;
      RAISE EXCEPTION 'FAIL: SECURITY DEFINER RPC lacks pinned search_path: %', v_missing;
    END IF;
  END LOOP;
  RAISE NOTICE 'PASS: all 15 legacy production-contract SECURITY DEFINER RPCs have pinned search_path';
END
$verify$;
