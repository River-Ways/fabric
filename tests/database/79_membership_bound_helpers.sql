-- Legacy helper RPCs must enforce target-business or self-only authority.
BEGIN;
DO $helper_scope$
DECLARE v_def text; v_sig text;
BEGIN
  v_sig:='public.update_leave_balance(uuid,uuid,numeric,text)';
  SELECT pg_get_functiondef(v_sig::regprocedure) INTO v_def;
  IF position('WHERE id=p_staff_id' IN v_def)=0
     OR position('s.user_id=auth.uid()' IN v_def)=0
     OR position('s.business_id=v_target.business_id' IN v_def)=0
     OR position('s.is_active IS TRUE' IN v_def)=0
     OR position('s.active IS TRUE' IN v_def)=0
     OR position('get_current_staff()' IN v_def)>0
     OR position('v_balance.id' IN v_def)=0
     OR position('v_actor.role IS NULL' IN v_def)=0 THEN
    RAISE EXCEPTION 'TEST FAIL: update_leave_balance is not target-business scoped';
  END IF;

  v_sig:='public.increment_saved_search_use(uuid)';
  SELECT pg_get_functiondef(v_sig::regprocedure) INTO v_def;
  IF position('FROM public.saved_searches' IN v_def)=0
     OR position('s.user_id=auth.uid()' IN v_def)=0
     OR position('s.business_id=v_business' IN v_def)=0
     OR position('s.is_active IS TRUE' IN v_def)=0
     OR position('s.active IS TRUE' IN v_def)=0
     OR position('v_user IS DISTINCT FROM auth.uid()' IN v_def)=0
     OR position('get_current_staff()' IN v_def)>0 THEN
    RAISE EXCEPTION 'TEST FAIL: increment_saved_search_use is not owner/shared and tenant scoped';
  END IF;

  v_sig:='public.link_meeting_to_crm(uuid,text,uuid)';
  SELECT pg_get_functiondef(v_sig::regprocedure) INTO v_def;
  IF position('FROM public.meetings' IN v_def)=0
     OR position('s.user_id=auth.uid()' IN v_def)=0
     OR position('s.business_id=v_business' IN v_def)=0
     OR position('s.is_active IS TRUE' IN v_def)=0
     OR position('s.active IS TRUE' IN v_def)=0
     OR position('public.customers' IN v_def)=0
     OR position('get_current_staff()' IN v_def)>0 THEN
    RAISE EXCEPTION 'TEST FAIL: link_meeting_to_crm is not meeting-business scoped';
  END IF;

  v_sig:='public.increment_user_learning(uuid,text)';
  SELECT pg_get_functiondef(v_sig::regprocedure) INTO v_def;
  IF position('p_user_id IS DISTINCT FROM auth.uid()' IN v_def)=0
     OR position('p_field !~' IN v_def)=0
     OR position('WHERE user_id=auth.uid()' IN v_def)=0 THEN
    RAISE EXCEPTION 'TEST FAIL: increment_user_learning is not self-only';
  END IF;

  RAISE NOTICE 'PASS: helper RPCs require strict business membership or self-only authority';
END;
$helper_scope$;
ROLLBACK;
