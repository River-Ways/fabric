-- Make unified search honor the explicitly selected accessible business.
-- Never infer a tenant by taking the first staff row inside SECURITY DEFINER.

DROP FUNCTION IF EXISTS public.business_search(text,text[],integer);

CREATE OR REPLACE FUNCTION public.business_search(p_query TEXT,p_types TEXT[] DEFAULT NULL,p_limit INT DEFAULT 20,p_business_id UUID DEFAULT NULL) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path=public AS $$ DECLARE v_biz UUID;v_access_count INT;v_accessible BOOLEAN;v_q TEXT;v_lim INT;v_pattern TEXT;v_exact TEXT;v_prefix TEXT;v_per_type INT;v_results JSONB;v_counts JSONB;v_total INT;BEGIN
 IF p_business_id IS NULL THEN
  SELECT count(DISTINCT accessible.business_id) INTO v_access_count
    FROM public.get_current_accessible_businesses() accessible;
  IF COALESCE(v_access_count,0) <> 1 THEN
   RETURN jsonb_build_object('authorized',false,'results','[]'::jsonb,'counts','{}'::jsonb,'total',0,'query','','note','business_id_required');
  END IF;
  SELECT accessible.business_id INTO v_biz
    FROM public.get_current_accessible_businesses() accessible
   LIMIT 1;
 ELSE
  SELECT EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() accessible
    WHERE accessible.business_id = p_business_id
  ) INTO v_accessible;
  IF NOT COALESCE(v_accessible,false) THEN
   RETURN jsonb_build_object('authorized',false,'results','[]'::jsonb,'counts','{}'::jsonb,'total',0,'query','','note','business_not_accessible');
  END IF;
  v_biz := p_business_id;
 END IF;v_q:=btrim(COALESCE(p_query,''));IF length(v_q)<2 THEN RETURN jsonb_build_object('authorized',true,'results','[]'::jsonb,'counts','{}'::jsonb,'total',0,'query',v_q);END IF;v_lim:=GREATEST(1,LEAST(COALESCE(p_limit,20),100));v_per_type:=GREATEST(1,v_lim/3);v_pattern:=replace(replace(replace(v_q,'\','\\'),'%','\%'),'_','\_');v_exact:=lower(v_q);v_prefix:=v_pattern||'%';WITH hits AS (SELECT 'staff' type,s.id,s.name title,COALESCE(NULLIF(s.job_title,''),s.role) subtitle,s.email detail,s.created_at,'/app/people' route,CASE WHEN lower(s.name)=v_exact THEN 0 WHEN s.name ILIKE v_prefix ESCAPE '\' THEN 1 ELSE 2 END rank FROM public.staff s WHERE s.business_id=v_biz AND(s.name ILIKE '%'||v_pattern||'%' ESCAPE '\' OR COALESCE(s.email,'') ILIKE '%'||v_pattern||'%' ESCAPE '\') UNION ALL SELECT 'contact',c.id,c.name,COALESCE(c.company,''),COALESCE(c.email,''),c.created_at,'/app/crm',CASE WHEN lower(c.name)=v_exact THEN 0 WHEN c.name ILIKE v_prefix ESCAPE '\' THEN 1 ELSE 2 END FROM public.contacts c WHERE c.business_id=v_biz AND(c.name ILIKE '%'||v_pattern||'%' ESCAPE '\' OR COALESCE(c.email,'') ILIKE '%'||v_pattern||'%' ESCAPE '\') UNION ALL SELECT 'lead',l.id,l.full_name,COALESCE(l.company_name,l.status),COALESCE(l.email,''),l.created_at,'/app/leads',CASE WHEN lower(l.full_name)=v_exact THEN 0 WHEN l.full_name ILIKE v_prefix ESCAPE '\' THEN 1 ELSE 2 END FROM public.leads l WHERE l.business_id=v_biz AND(l.full_name ILIKE '%'||v_pattern||'%' ESCAPE '\' OR COALESCE(l.email,'') ILIKE '%'||v_pattern||'%' ESCAPE '\') UNION ALL SELECT 'task',t.id,t.title,COALESCE(t.status,t.priority),COALESCE(t.status,''),t.created_at,'/app/tasks',CASE WHEN lower(t.title)=v_exact THEN 0 WHEN t.title ILIKE v_prefix ESCAPE '\' THEN 1 ELSE 2 END FROM public.tasks t WHERE t.business_id=v_biz AND t.title ILIKE '%'||v_pattern||'%' ESCAPE '\'),filtered_hits AS (SELECT * FROM hits WHERE p_types IS NULL OR type = ANY(p_types)),capped AS (SELECT *,ROW_NUMBER() OVER(PARTITION BY type ORDER BY rank,created_at DESC) rn FROM filtered_hits) SELECT COALESCE(jsonb_agg(jsonb_build_object('type',type,'id',id,'title',title,'subtitle',subtitle,'detail',detail,'route',route,'created_at',created_at,'rank',rank) ORDER BY rank,created_at DESC),'[]'::jsonb),(SELECT COALESCE(jsonb_object_agg(type,cnt),'{}'::jsonb) FROM(SELECT type,count(*) cnt FROM filtered_hits GROUP BY type)x),(SELECT count(*) FROM filtered_hits) INTO v_results,v_counts,v_total FROM capped WHERE rn<=v_per_type;RETURN jsonb_build_object('authorized',true,'results',v_results,'counts',v_counts,'total',v_total,'query',v_q);END;$$;

REVOKE ALL ON FUNCTION public.business_search(text,text[],integer,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.business_search(text,text[],integer,uuid) TO authenticated;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  IF to_regprocedure('public.business_search(text,text[],integer)') IS NOT NULL
     OR to_regprocedure('public.business_search(text,text[],integer,uuid)') IS NULL THEN
    RAISE EXCEPTION 'business_search must expose only the explicit-business signature';
  END IF;
  SELECT pg_get_functiondef('public.business_search(text,text[],integer,uuid)'::regprocedure)
    INTO v_definition;
  IF position('GET_CURRENT_ACCESSIBLE_BUSINESSES' IN upper(v_definition)) = 0
     OR position('P_BUSINESS_ID' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'business_search is missing its server-validated business boundary';
  END IF;
  IF NOT has_function_privilege('authenticated','public.business_search(text,text[],integer,uuid)','EXECUTE')
     OR has_function_privilege('anon','public.business_search(text,text[],integer,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'business_search execute grants are not authenticated-only';
  END IF;
END
$verify$;

NOTIFY pgrst, 'reload schema';
