-- Business search must be scoped to the active workspace or a unique active membership.
BEGIN;
DO $business_search_scope$
DECLARE v_def text;
BEGIN
 SELECT pg_get_functiondef('public.business_search(uuid,text,text[],integer)'::regprocedure) INTO v_def;
 IF position('p_business_id' IN v_def)=0
   OR position('s.user_id=auth.uid()' IN v_def)=0
   OR position('s.business_id=v_biz' IN v_def)=0
   OR position('s.is_active IS TRUE' IN v_def)=0
   OR position('s.active IS TRUE' IN v_def)=0
   OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: explicit business_search is not active-workspace scoped';
 END IF;
 SELECT pg_get_functiondef('public.business_search(text,text[],integer)'::regprocedure) INTO v_def;
 IF position('HAVING count(DISTINCT s.business_id)=1' IN v_def)=0
   OR position('s.is_active IS TRUE' IN v_def)=0
   OR position('s.active IS TRUE' IN v_def)=0
   OR position('public.business_search(v_business,p_query,p_types,p_limit)' IN v_def)=0
   OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: legacy business_search must fail closed for multi-business callers';
 END IF;
 RAISE NOTICE 'PASS: business search is explicit-workspace scoped';
END;
$business_search_scope$;
ROLLBACK;
