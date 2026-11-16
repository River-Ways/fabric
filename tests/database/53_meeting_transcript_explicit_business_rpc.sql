-- save_transcript must be caller-authenticated, tenant-bound to the
-- meeting's business, and conditional on the active processing claim.
DO $test$
DECLARE
  v_definition text;
BEGIN
  IF to_regprocedure('public.save_transcript(uuid,text,text,integer,jsonb,text,text[])') IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: save_transcript signature is missing';
  END IF;

  SELECT pg_get_functiondef(
    'public.save_transcript(uuid,text,text,integer,jsonb,text,text[])'::regprocedure
  ) INTO v_definition;

  IF position('auth.uid()' IN v_definition) = 0
     OR position('s.business_id = v_business_id' IN v_definition) = 0
     OR position('transcript_status = ''processing''' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: transcript RPC does not enforce caller, tenant and claim state';
  END IF;
  IF position('LIMIT 1' IN upper(v_definition)) > 0
     OR position('meeting_participants' IN v_definition) = 0
     OR position('m.created_by = v_staff_id' IN v_definition) = 0
     OR position('mp.status IN (''invited'', ''joined'', ''left'')' IN v_definition) = 0
     OR position('COALESCE(s.active, true)' IN v_definition) = 0
     OR position('COALESCE(s.is_active, true)' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: transcript RPC lacks organizer/participant authorization, uses arbitrary membership, or drops legacy active-flag semantics';
  END IF;

  IF has_function_privilege('anon', 'public.save_transcript(uuid,text,text,integer,jsonb,text,text[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anon must not execute save_transcript';
  END IF;
  IF has_function_privilege('service_role', 'public.save_transcript(uuid,text,text,integer,jsonb,text,text[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: service_role must not execute caller-authenticated save_transcript';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.save_transcript(uuid,text,text,integer,jsonb,text,text[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated callers must execute save_transcript';
  END IF;

  RAISE NOTICE 'PASS: transcript RPC requires caller identity, exact meeting tenant and processing claim';
END
$test$;


-- Runtime authorization regression. These fixtures are synthetic and rolled
-- back. Execute the RPC as the authenticated role so the caller JWT contract
-- is exercised rather than inferred from the function source.
BEGIN;

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.set_transcript_claims(p_user uuid)
RETURNS void LANGUAGE sql AS $claims$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user::text, 'role', 'authenticated')::text,
    false
  );
$claims$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.set_transcript_claims(uuid) TO authenticated;

DO $fixtures$
DECLARE
  v_org uuid := 'c0000000-0000-4000-8000-000000000001';
  v_biz uuid := 'c0000000-0000-4000-8000-000000000002';
  v_other_biz uuid := 'c0000000-0000-4000-8000-000000000003';
  v_host uuid := 'c0000000-0000-4000-8000-000000000004';
  v_participant uuid := 'c0000000-0000-4000-8000-000000000005';
  v_outsider uuid := 'c0000000-0000-4000-8000-000000000006';
  v_other_owner uuid := 'c0000000-0000-4000-8000-000000000007';
  v_host_staff uuid := 'c0000000-0000-4000-8000-000000000010';
  v_participant_staff uuid := 'c0000000-0000-4000-8000-000000000011';
  v_other_staff uuid := 'c0000000-0000-4000-8000-000000000012';
  v_host_meeting uuid := 'c0000000-0000-4000-8000-000000000020';
  v_joined_meeting uuid := 'c0000000-0000-4000-8000-000000000021';
  v_removed_meeting uuid := 'c0000000-0000-4000-8000-000000000022';
  v_cross_tenant_meeting uuid := 'c0000000-0000-4000-8000-000000000023';
BEGIN
  INSERT INTO public.organizations(id,name)
  VALUES (v_org,'Transcript RPC Test Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses(id,name,organization_id)
  VALUES
    (v_biz,'Transcript RPC Test Business',v_org),
    (v_other_biz,'Transcript RPC Other Business',v_org)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users(id,email,raw_user_meta_data)
  VALUES
    (v_host,'transcript.host@probe.test','{"full_name":"Transcript Host"}'::jsonb),
    (v_participant,'transcript.participant@probe.test','{"full_name":"Transcript Participant"}'::jsonb),
    (v_outsider,'transcript.outsider@probe.test','{"full_name":"Transcript Outsider"}'::jsonb),
    (v_other_owner,'transcript.other-owner@probe.test','{"full_name":"Transcript Other Owner"}'::jsonb)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff(id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active)
  VALUES
    (v_host_staff,v_biz,v_host,'Transcript Host','Transcript Host','transcript.host@probe.test','owner','owner',true,true),
    (v_participant_staff,v_biz,v_participant,'Transcript Participant','Transcript Participant','transcript.participant@probe.test','staff','staff',true,true),
    (v_other_staff,v_other_biz,v_other_owner,'Transcript Other Owner','Transcript Other Owner','transcript.other-owner@probe.test','owner','owner',true,true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.meetings(id,business_id,staff_id,created_by,title,date,start_time,transcript_status)
  VALUES
    (v_host_meeting,v_biz,v_host_staff,v_host_staff,'Host transcript access',CURRENT_DATE,TIME '09:00','processing'),
    (v_joined_meeting,v_biz,v_host_staff,v_host_staff,'Joined participant access',CURRENT_DATE,TIME '10:00','processing'),
    (v_removed_meeting,v_biz,v_host_staff,v_host_staff,'Removed participant denied',CURRENT_DATE,TIME '11:00','processing'),
    (v_cross_tenant_meeting,v_other_biz,v_other_staff,v_other_staff,'Cross tenant denied',CURRENT_DATE,TIME '12:00','processing')
  ON CONFLICT (id) DO UPDATE SET transcript_status='processing';

  INSERT INTO public.meeting_participants(meeting_id,staff_id,user_id,role,status)
  VALUES
    (v_joined_meeting,v_participant_staff,v_participant,'participant','joined'),
    (v_removed_meeting,v_participant_staff,v_participant,'participant','removed')
  ON CONFLICT DO NOTHING;
END
$fixtures$;

SET LOCAL ROLE authenticated;

DO $host_access$
DECLARE v_result jsonb;
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000004');
  v_result := public.save_transcript(
    'c0000000-0000-4000-8000-000000000020',
    'Host authorized transcript',
    'en', 10, NULL, NULL, NULL
  );
  IF v_result->>'transcript_id' IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: meeting organizer could not save transcript';
  END IF;
  RAISE NOTICE 'PASS: meeting organizer can save transcript';
END
$host_access$;

DO $joined_access$
DECLARE v_result jsonb;
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000005');
  v_result := public.save_transcript(
    'c0000000-0000-4000-8000-000000000021',
    'Joined participant authorized transcript',
    'en', 10, NULL, NULL, NULL
  );
  IF v_result->>'transcript_id' IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: joined meeting participant could not save transcript';
  END IF;
  RAISE NOTICE 'PASS: active meeting participant can save transcript';
END
$joined_access$;

DO $removed_denied$
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000005');
  BEGIN
    PERFORM public.save_transcript(
      'c0000000-0000-4000-8000-000000000022',
      'Must not be stored for removed participant',
      'en', 10, NULL, NULL, NULL
    );
    RAISE EXCEPTION 'TEST FAIL: removed participant saved a transcript';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: removed participant is denied transcript access';
  END;
END
$removed_denied$;

DO $outsider_denied$
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000006');
  BEGIN
    PERFORM public.save_transcript(
      'c0000000-0000-4000-8000-000000000020',
      'Must not be stored for unrelated user',
      'en', 10, NULL, NULL, NULL
    );
    RAISE EXCEPTION 'TEST FAIL: unrelated business member saved a transcript';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: unrelated user is denied transcript access';
  END;
END
$outsider_denied$;

DO $cross_tenant_denied$
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000004');
  BEGIN
    PERFORM public.save_transcript(
      'c0000000-0000-4000-8000-000000000023',
      'Must not be stored across tenants',
      'en', 10, NULL, NULL, NULL
    );
    RAISE EXCEPTION 'TEST FAIL: cross-tenant transcript write succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-tenant transcript write is denied';
  END;
END
$cross_tenant_denied$;

RESET ROLE;

DO $readback$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.meeting_transcripts
    WHERE meeting_id = 'c0000000-0000-4000-8000-000000000022'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: denied participant created transcript data';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.meeting_transcripts
    WHERE meeting_id = 'c0000000-0000-4000-8000-000000000023'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant caller created transcript data';
  END IF;
  RAISE NOTICE 'PASS: denied transcript attempts created no transcript rows';
END
$readback$;

ROLLBACK;

     OR position('s.business_id = v_business_id' IN v_definition) = 0
     OR position('transcript_status = ''processing''' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: transcript RPC does not enforce caller, tenant and claim state';
  END IF;
  IF position('LIMIT 1' IN upper(v_definition)) > 0
     OR position('meeting_participants' IN v_definition) = 0
     OR position('m.created_by = v_staff_id' IN v_definition) = 0
     OR position('mp.status IN (''invited'', ''joined'', ''left'')' IN v_definition) = 0
     OR position('COALESCE(s.active, true)' IN v_definition) = 0
     OR position('COALESCE(s.is_active, true)' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: transcript RPC lacks organizer/participant authorization, uses arbitrary membership, or drops legacy active-flag semantics';
  END IF;

  RAISE NOTICE 'PASS: transcript RPC requires caller identity, exact meeting tenant and processing claim';
END
$test$;


-- Runtime authorization regression. These fixtures are synthetic and rolled
-- back. Execute the RPC as the authenticated role so the caller JWT contract
-- is exercised rather than inferred from the function source.


CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.set_transcript_claims(p_user uuid)
RETURNS void LANGUAGE sql AS $claims$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user::text, 'role', 'authenticated')::text,
    false
  );
$claims$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.set_transcript_claims(uuid) TO authenticated;

DO $fixtures$
DECLARE
  v_org uuid := 'c0000000-0000-4000-8000-000000000001';
  v_biz uuid := 'c0000000-0000-4000-8000-000000000002';
  v_other_biz uuid := 'c0000000-0000-4000-8000-000000000003';
  v_host uuid := 'c0000000-0000-4000-8000-000000000004';
  v_participant uuid := 'c0000000-0000-4000-8000-000000000005';
  v_outsider uuid := 'c0000000-0000-4000-8000-000000000006';
  v_other_owner uuid := 'c0000000-0000-4000-8000-000000000007';
  v_host_staff uuid := 'c0000000-0000-4000-8000-000000000010';
  v_participant_staff uuid := 'c0000000-0000-4000-8000-000000000011';
  v_other_staff uuid := 'c0000000-0000-4000-8000-000000000012';
  v_host_meeting uuid := 'c0000000-0000-4000-8000-000000000020';
  v_joined_meeting uuid := 'c0000000-0000-4000-8000-000000000021';
  v_removed_meeting uuid := 'c0000000-0000-4000-8000-000000000022';
  v_cross_tenant_meeting uuid := 'c0000000-0000-4000-8000-000000000023';
BEGIN
  INSERT INTO public.organizations(id,name)
  VALUES (v_org,'Transcript RPC Test Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses(id,name,organization_id)
  VALUES
    (v_biz,'Transcript RPC Test Business',v_org),
    (v_other_biz,'Transcript RPC Other Business',v_org)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users(id,email,raw_user_meta_data)
  VALUES
    (v_host,'transcript.host@probe.test','{"full_name":"Transcript Host"}'::jsonb),
    (v_participant,'transcript.participant@probe.test','{"full_name":"Transcript Participant"}'::jsonb),
    (v_outsider,'transcript.outsider@probe.test','{"full_name":"Transcript Outsider"}'::jsonb),
    (v_other_owner,'transcript.other-owner@probe.test','{"full_name":"Transcript Other Owner"}'::jsonb)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff(id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active)
  VALUES
    (v_host_staff,v_biz,v_host,'Transcript Host','Transcript Host','transcript.host@probe.test','owner','owner',true,true),
    (v_participant_staff,v_biz,v_participant,'Transcript Participant','Transcript Participant','transcript.participant@probe.test','staff','staff',true,true),
    (v_other_staff,v_other_biz,v_other_owner,'Transcript Other Owner','Transcript Other Owner','transcript.other-owner@probe.test','owner','owner',true,true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.meetings(id,business_id,staff_id,created_by,title,date,start_time,transcript_status)
  VALUES
    (v_host_meeting,v_biz,v_host_staff,v_host_staff,'Host transcript access',CURRENT_DATE,TIME '09:00','processing'),
    (v_joined_meeting,v_biz,v_host_staff,v_host_staff,'Joined participant access',CURRENT_DATE,TIME '10:00','processing'),
    (v_removed_meeting,v_biz,v_host_staff,v_host_staff,'Removed participant denied',CURRENT_DATE,TIME '11:00','processing'),
    (v_cross_tenant_meeting,v_other_biz,v_other_staff,v_other_staff,'Cross tenant denied',CURRENT_DATE,TIME '12:00','processing')
  ON CONFLICT (id) DO UPDATE SET transcript_status='processing';

  INSERT INTO public.meeting_participants(meeting_id,staff_id,user_id,role,status)
  VALUES
    (v_joined_meeting,v_participant_staff,v_participant,'participant','joined'),
    (v_removed_meeting,v_participant_staff,v_participant,'participant','removed')
  ON CONFLICT DO NOTHING;
END
$fixtures$;

SET LOCAL ROLE authenticated;

DO $host_access$
DECLARE v_result jsonb;
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000004');
  v_result := public.save_transcript(
    'c0000000-0000-4000-8000-000000000020',
    'Host authorized transcript',
    'en', 10, NULL, NULL, NULL
  );
  IF v_result->>'transcript_id' IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: meeting organizer could not save transcript';
  END IF;
  RAISE NOTICE 'PASS: meeting organizer can save transcript';
END
$host_access$;

DO $joined_access$
DECLARE v_result jsonb;
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000005');
  v_result := public.save_transcript(
    'c0000000-0000-4000-8000-000000000021',
    'Joined participant authorized transcript',
    'en', 10, NULL, NULL, NULL
  );
  IF v_result->>'transcript_id' IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: joined meeting participant could not save transcript';
  END IF;
  RAISE NOTICE 'PASS: active meeting participant can save transcript';
END
$joined_access$;

DO $removed_denied$
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000005');
  BEGIN
    PERFORM public.save_transcript(
      'c0000000-0000-4000-8000-000000000022',
      'Must not be stored for removed participant',
      'en', 10, NULL, NULL, NULL
    );
    RAISE EXCEPTION 'TEST FAIL: removed participant saved a transcript';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: removed participant is denied transcript access';
  END;
END
$removed_denied$;

DO $outsider_denied$
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000006');
  BEGIN
    PERFORM public.save_transcript(
      'c0000000-0000-4000-8000-000000000020',
      'Must not be stored for unrelated user',
      'en', 10, NULL, NULL, NULL
    );
    RAISE EXCEPTION 'TEST FAIL: unrelated business member saved a transcript';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: unrelated user is denied transcript access';
  END;
END
$outsider_denied$;

DO $cross_tenant_denied$
BEGIN
  PERFORM tests.set_transcript_claims('c0000000-0000-4000-8000-000000000004');
  BEGIN
    PERFORM public.save_transcript(
      'c0000000-0000-4000-8000-000000000023',
      'Must not be stored across tenants',
      'en', 10, NULL, NULL, NULL
    );
    RAISE EXCEPTION 'TEST FAIL: cross-tenant transcript write succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-tenant transcript write is denied';
  END;
END
$cross_tenant_denied$;

RESET ROLE;

DO $readback$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.meeting_transcripts
    WHERE meeting_id = 'c0000000-0000-4000-8000-000000000022'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: denied participant created transcript data';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.meeting_transcripts
    WHERE meeting_id = 'c0000000-0000-4000-8000-000000000023'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant caller created transcript data';
  END IF;
  RAISE NOTICE 'PASS: denied transcript attempts created no transcript rows';
END
$readback$;

ROLLBACK;
