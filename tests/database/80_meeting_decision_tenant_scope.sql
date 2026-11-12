-- Meeting and decision RPCs authorize against the target record's business.
BEGIN;
DO $meeting_scope$
DECLARE v_def text; v_sig text;
BEGIN
 v_sig:='public.generate_meeting_report(uuid,boolean)';
 SELECT pg_get_functiondef(v_sig::regprocedure) INTO v_def;
 IF position('FROM public.meetings' IN v_def)=0 OR position('s.user_id=auth.uid()' IN v_def)=0
   OR position('s.business_id=v_business_id' IN v_def)=0 OR position('s.is_active IS TRUE' IN v_def)=0
   OR position('s.active IS TRUE' IN v_def)=0 OR position('auth.role() = ''service_role''' IN v_def)=0
   OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: generate_meeting_report is not target-meeting scoped';
 END IF;
 v_sig:='public.get_meeting_reports(uuid)';
 SELECT pg_get_functiondef(v_sig::regprocedure) INTO v_def;
 IF position('FROM public.meetings' IN v_def)=0 OR position('s.user_id=auth.uid()' IN v_def)=0
   OR position('s.business_id=v_business_id' IN v_def)=0 OR position('s.is_active IS TRUE' IN v_def)=0
   OR position('s.active IS TRUE' IN v_def)=0 OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: get_meeting_reports is not target-meeting scoped';
 END IF;
 v_sig:='public.record_decision_learning(uuid,text,text,text,text[])';
 SELECT pg_get_functiondef(v_sig::regprocedure) INTO v_def;
 IF position('FROM public.decisions d' IN v_def)=0 OR position('s.user_id=auth.uid()' IN v_def)=0
   OR position('s.business_id=v_decision.business_id' IN v_def)=0 OR position('s.is_active IS TRUE' IN v_def)=0
   OR position('s.active IS TRUE' IN v_def)=0 OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: record_decision_learning is not decision-business scoped';
 END IF;
 v_sig:='public.get_ticket_with_replies(uuid)';
 SELECT pg_get_functiondef(v_sig::regprocedure) INTO v_def;
 IF position('FROM public.tickets t' IN v_def)=0 OR position('s.user_id=auth.uid()' IN v_def)=0
   OR position('s.business_id=v_business_id' IN v_def)=0 OR position('s.is_active IS TRUE' IN v_def)=0
   OR position('s.active IS TRUE' IN v_def)=0 OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: get_ticket_with_replies is not ticket-business scoped';
 END IF;
 FOREACH v_sig IN ARRAY ARRAY[
   'public.join_meeting(uuid,text)','public.leave_meeting(uuid,uuid)',
   'public.record_meeting_participant_event(uuid,uuid,text,jsonb)'
 ] LOOP
   EXECUTE format('SELECT pg_get_functiondef(%L::regprocedure)',v_sig) INTO v_def;
   IF position('FROM public.staff s' IN v_def)=0 OR position('s.user_id = auth.uid()' IN v_def)=0
     OR position('s.is_active IS TRUE' IN v_def)=0 OR position('s.active IS TRUE' IN v_def)=0
     OR position('get_current_staff()' IN v_def)>0 THEN
     RAISE EXCEPTION 'TEST FAIL: % does not require active staff membership',v_sig;
   END IF;
 END LOOP;
 v_sig:='public.join_meeting(uuid,text)';
 SELECT pg_get_functiondef(v_sig::regprocedure) INTO v_def;
 IF position('p_guest_token' IN v_def)=0 OR position('guest_token = p_guest_token' IN v_def)=0 THEN
   RAISE EXCEPTION 'TEST FAIL: guest token join path was not preserved';
 END IF;
 RAISE NOTICE 'PASS: meeting, decision and ticket RPCs enforce target-business membership';
END;
$meeting_scope$;
ROLLBACK;
