-- Metric target RPCs require active owner/admin membership and no arbitrary workspace fallback.
BEGIN;
DO $metric_scope$
DECLARE v_def text;
BEGIN
 SELECT pg_get_functiondef('public.set_metric_target(text,numeric,uuid,date)'::regprocedure) INTO v_def;
 IF position('s.user_id=auth.uid()' IN v_def)=0
   OR position('s.business_id=v_business' IN v_def)=0
   OR position('s.is_active IS TRUE' IN v_def)=0 OR position('s.active IS TRUE' IN v_def)=0
   OR position('s.role IN (''owner'',''admin'')' IN v_def)=0
   OR position('HAVING count(DISTINCT s.business_id)=1' IN v_def)=0
   OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: set_metric_target is not strict active owner/admin scoped';
 END IF;
 SELECT pg_get_functiondef('public.clear_metric_target(text,uuid)'::regprocedure) INTO v_def;
 IF position('s.user_id=auth.uid()' IN v_def)=0
   OR position('s.business_id=v_business' IN v_def)=0
   OR position('s.is_active IS TRUE' IN v_def)=0 OR position('s.active IS TRUE' IN v_def)=0
   OR position('s.role IN (''owner'',''admin'')' IN v_def)=0
   OR position('HAVING count(DISTINCT s.business_id)=1' IN v_def)=0
   OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: clear_metric_target is not strict active owner/admin scoped';
 END IF;
 SELECT pg_get_functiondef('public.list_metric_targets(uuid)'::regprocedure) INTO v_def;
 IF position('active_businesses' IN v_def)=0
   OR position('s.user_id=auth.uid()' IN v_def)=0
   OR position('s.is_active IS TRUE' IN v_def)=0
   OR position('s.active IS TRUE' IN v_def)=0
   OR position('get_current_staff()' IN v_def)>0 THEN
   RAISE EXCEPTION 'TEST FAIL: list_metric_targets does not require an active explicit or unique business';
 END IF;
 RAISE NOTICE 'PASS: metric target read/write RPCs require explicit or unique active business membership';
END;
$metric_scope$;
ROLLBACK;
