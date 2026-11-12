-- Metric target RPCs must never pick an arbitrary membership for multi-business users.
-- Explicit business IDs are preferred; omitted IDs are accepted only when the
-- caller has exactly one strictly active business membership.

CREATE OR REPLACE FUNCTION public.set_metric_target(
  p_metric_key text,p_target_value numeric,p_business_id uuid DEFAULT NULL,p_target_date date DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_business uuid; v_staff_id uuid; v_rows integer:=0; v_target_date date;
BEGIN
  IF p_metric_key IS NULL OR length(btrim(p_metric_key))=0 THEN
    RAISE EXCEPTION USING errcode='22023',message='METRIC_KEY_REQUIRED';
  END IF;
  IF p_target_value IS NULL OR p_target_value<=0 THEN
    RAISE EXCEPTION USING errcode='22023',message='TARGET_MUST_BE_POSITIVE';
  END IF;
  v_business:=p_business_id;
  IF v_business IS NULL THEN
    SELECT min(s.business_id) INTO v_business FROM public.staff s
    WHERE s.user_id=auth.uid() AND s.is_active IS TRUE AND s.active IS TRUE
    HAVING count(DISTINCT s.business_id)=1;
  END IF;
  IF v_business IS NULL THEN RAISE EXCEPTION USING errcode='42501',message='NOT_PERMITTED'; END IF;
  SELECT s.id INTO v_staff_id FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business
    AND s.is_active IS TRUE AND s.active IS TRUE AND s.role IN ('owner','admin')
  LIMIT 1;
  IF v_staff_id IS NULL THEN RAISE EXCEPTION USING errcode='42501',message='NOT_PERMITTED'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.metric_definitions d WHERE d.key=p_metric_key) THEN
    RAISE EXCEPTION USING errcode='22023',message='UNKNOWN_METRIC';
  END IF;
  v_target_date:=COALESCE(p_target_date,current_date);
  UPDATE public.kpi_metrics SET target_value=p_target_value
  WHERE business_id=v_business AND metric_key=p_metric_key;
  GET DIAGNOSTICS v_rows=ROW_COUNT;
  IF v_rows=0 THEN
    INSERT INTO public.kpi_metrics(
      business_id,metric_key,current_value,target_value,period_start,period_end,data_source,source_detail
    )
    SELECT v_business,d.key,NULL,p_target_value,date_trunc('month',current_date)::date,
      date_trunc('month',current_date)::date,d.sources::text,
      jsonb_build_object('target_only',true,'target_date',v_target_date)
    FROM public.metric_definitions d WHERE d.key=p_metric_key;
    v_rows:=1;
  END IF;
  RETURN jsonb_build_object('ok',true,'business_id',v_business,'metric_key',p_metric_key,
    'target_value',p_target_value,'target_date',v_target_date,'rows_updated',v_rows);
END;
$$;

CREATE OR REPLACE FUNCTION public.clear_metric_target(p_metric_key text,p_business_id uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_business uuid; v_staff_id uuid; v_rows integer:=0;
BEGIN
  IF p_metric_key IS NULL OR length(btrim(p_metric_key))=0 THEN
    RAISE EXCEPTION USING errcode='22023',message='METRIC_KEY_REQUIRED';
  END IF;
  v_business:=p_business_id;
  IF v_business IS NULL THEN
    SELECT min(s.business_id) INTO v_business FROM public.staff s
    WHERE s.user_id=auth.uid() AND s.is_active IS TRUE AND s.active IS TRUE
    HAVING count(DISTINCT s.business_id)=1;
  END IF;
  IF v_business IS NULL THEN RAISE EXCEPTION USING errcode='42501',message='NOT_PERMITTED'; END IF;
  SELECT s.id INTO v_staff_id FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business
    AND s.is_active IS TRUE AND s.active IS TRUE AND s.role IN ('owner','admin')
  LIMIT 1;
  IF v_staff_id IS NULL THEN RAISE EXCEPTION USING errcode='42501',message='NOT_PERMITTED'; END IF;
  UPDATE public.kpi_metrics SET target_value=NULL
  WHERE business_id=v_business AND metric_key=p_metric_key;
  GET DIAGNOSTICS v_rows=ROW_COUNT;
  RETURN jsonb_build_object('ok',true,'business_id',v_business,'metric_key',p_metric_key,'rows_cleared',v_rows);
END;
$$;

CREATE OR REPLACE FUNCTION public.list_metric_targets(p_business_id uuid DEFAULT NULL)
RETURNS TABLE(
  metric_key text,label text,category text,unit text,dimension text,direction text,
  weight numeric,current_value numeric,target_value numeric,target_date date,
  period_end date,is_scored boolean
)
LANGUAGE sql SECURITY DEFINER SET search_path='' STABLE
AS $$
WITH active_businesses AS (
  SELECT s.business_id FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.is_active IS TRUE AND s.active IS TRUE
  GROUP BY s.business_id
),
target_business AS (
  SELECT COALESCE(p_business_id,
    (SELECT min(ab.business_id) FROM active_businesses ab HAVING count(*)=1)
  ) AS business_id
)
SELECT d.key,COALESCE(hm.label,d.name),NULL::text,d.unit,hm.dimension,hm.direction,hm.weight,
  km.current_value,km.target_value,NULL::date,km.period_end,
  (km.current_value IS NOT NULL AND km.target_value IS NOT NULL AND km.target_value<>0)
FROM target_business tb
JOIN public.metric_definitions d ON true
LEFT JOIN public.health_metric_map hm ON hm.metric_key=d.key
LEFT JOIN LATERAL(
  SELECT k.current_value,k.target_value,k.period_end FROM public.kpi_metrics k
  WHERE k.business_id=tb.business_id AND k.metric_key=d.key
  ORDER BY k.period_end DESC NULLS LAST LIMIT 1
) km ON true
WHERE tb.business_id IS NOT NULL
  AND EXISTS(SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid()
    AND s.business_id=tb.business_id AND s.is_active IS TRUE AND s.active IS TRUE)
ORDER BY (CASE WHEN hm.dimension IS NULL THEN 1 ELSE 0 END),hm.dimension,d.name;
$$;

REVOKE ALL ON FUNCTION public.set_metric_target(text,numeric,uuid,date) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.clear_metric_target(text,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.list_metric_targets(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.set_metric_target(text,numeric,uuid,date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.clear_metric_target(text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_metric_targets(uuid) TO authenticated;
