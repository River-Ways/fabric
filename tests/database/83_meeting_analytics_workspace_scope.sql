-- Meeting analytics overloads must never choose an arbitrary membership.
BEGIN;
DO $meeting_analytics_scope$
DECLARE v_def text;
BEGIN
 SELECT pg_get_functiondef('public.meeting_analytics(uuid,integer)'::regprocedure) INTO v_def;
 IF position('p_business_id' IN v_def)=0 OR position('s.user_id=auth.uid()' IN v_def)=0
   OR position('s.business_id=v_business_id' IN v_def)=0
   OR position('s.is_active IS TRUE' IN v_def)=0 OR position('s.active IS TRUE' IN v_def)=0
   OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: explicit meeting analytics is not workspace scoped';
 END IF;
 SELECT pg_get_functiondef('public.meeting_analytics(integer)'::regprocedure) INTO v_def;
 IF position('HAVING count(DISTINCT s.business_id)=1' IN v_def)=0
   OR position('s.is_active IS TRUE' IN v_def)=0 OR position('s.active IS TRUE' IN v_def)=0
   OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: legacy period analytics must fail closed for multi-business users';
 END IF;
 SELECT pg_get_functiondef('public.meeting_analytics(uuid)'::regprocedure) INTO v_def;
 IF position('s.business_id=p_business_id' IN v_def)=0
   OR position('s.is_active IS TRUE' IN v_def)=0 OR position('s.active IS TRUE' IN v_def)=0
   OR position('assert_business_access' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: business-id analytics does not require active membership';
 END IF;
 SELECT pg_get_functiondef('public.meeting_analytics()'::regprocedure) INTO v_def;
 IF position('having count(DISTINCT s.business_id)=1' IN v_def)=0
   OR position('s.is_active IS TRUE' IN v_def)=0 OR position('s.active IS TRUE' IN v_def)=0 THEN
   RAISE EXCEPTION 'TEST FAIL: no-arg analytics must require a unique active workspace';
 END IF;
 RAISE NOTICE 'PASS: all meeting analytics overloads use active workspace authority';
END;
$meeting_analytics_scope$;
ROLLBACK;
