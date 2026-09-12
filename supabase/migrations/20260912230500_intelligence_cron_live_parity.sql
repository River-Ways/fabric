-- Reconcile intelligence background jobs with the live Supabase cron schema.
-- The project installs pg_cron in schema `cron`, not `extensions`.
-- Also allow the privileged cron fan-out to refresh metrics while retaining
-- caller-level tenant authorization for authenticated clients.

\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION public.refresh_business_metrics(p_business_id uuid)
RETURNS TABLE(metric_key text, status text, sample_size integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE n integer; v numeric;
BEGIN
  IF current_user <> 'postgres' THEN
    PERFORM public.assert_business_access(p_business_id);
  END IF;

  SELECT count(*) INTO n
  FROM public.invoices i
  WHERE i.business_id = p_business_id
    AND lower(i.status) = 'paid'
    AND i.created_at >= now() - interval '90 days';
  SELECT coalesce(sum(i.total), 0) INTO v
  FROM public.invoices i
  WHERE i.business_id = p_business_id
    AND lower(i.status) = 'paid'
    AND i.created_at >= now() - interval '90 days';
  UPDATE public.kpi_metrics k
  SET current_value = CASE WHEN n >= 1 THEN v ELSE NULL END,
      sample_size = n,
      confidence = CASE WHEN n >= 10 THEN 'high' WHEN n >= 3 THEN 'medium' WHEN n >= 1 THEN 'low' ELSE 'insufficient' END,
      last_calculated_at = now(), data_source = 'invoices', as_of = now()
  WHERE k.business_id = p_business_id AND k.metric_key = 'revenue_collected' AND k.period_end = current_date;
  IF NOT FOUND THEN
    INSERT INTO public.kpi_metrics(business_id,metric_key,current_value,sample_size,confidence,period_start,period_end,last_calculated_at,data_source,as_of)
    VALUES(p_business_id,'revenue_collected',CASE WHEN n >= 1 THEN v ELSE NULL END,n,CASE WHEN n >= 10 THEN 'high' WHEN n >= 3 THEN 'medium' WHEN n >= 1 THEN 'low' ELSE 'insufficient' END,current_date-90,current_date,now(),'invoices',now());
  END IF;
  RETURN QUERY SELECT 'revenue_collected'::text,'ok'::text,n;

  SELECT count(*) INTO n
  FROM public.deals d
  WHERE d.business_id = p_business_id
    AND lower(d.stage) NOT IN ('won','lost','closed_won','closed-won','closed-lost');
  SELECT coalesce(sum(d.value), 0) INTO v
  FROM public.deals d
  WHERE d.business_id = p_business_id
    AND lower(d.stage) NOT IN ('won','lost','closed_won','closed-won','closed-lost');
  UPDATE public.kpi_metrics k
  SET current_value = CASE WHEN n >= 1 THEN v ELSE NULL END,
      sample_size = n,
      confidence = CASE WHEN n >= 10 THEN 'high' WHEN n >= 3 THEN 'medium' WHEN n >= 1 THEN 'low' ELSE 'insufficient' END,
      last_calculated_at = now(), data_source = 'deals', as_of = now()
  WHERE k.business_id = p_business_id AND k.metric_key = 'pipeline_value' AND k.period_end = current_date;
  IF NOT FOUND THEN
    INSERT INTO public.kpi_metrics(business_id,metric_key,current_value,sample_size,confidence,period_start,period_end,last_calculated_at,data_source,as_of)
    VALUES(p_business_id,'pipeline_value',CASE WHEN n >= 1 THEN v ELSE NULL END,n,CASE WHEN n >= 10 THEN 'high' WHEN n >= 3 THEN 'medium' WHEN n >= 1 THEN 'low' ELSE 'insufficient' END,current_date,current_date,now(),'deals',now());
  END IF;
  RETURN QUERY SELECT 'pipeline_value'::text,'ok'::text,n;

  SELECT count(*) INTO n FROM public.staff s WHERE s.business_id = p_business_id;
  UPDATE public.kpi_metrics k
  SET current_value = n, sample_size = n,
      confidence = CASE WHEN n >= 10 THEN 'high' WHEN n >= 3 THEN 'medium' WHEN n >= 1 THEN 'low' ELSE 'insufficient' END,
      last_calculated_at = now(), data_source = 'staff', as_of = now()
  WHERE k.business_id = p_business_id AND k.metric_key = 'headcount' AND k.period_end = current_date;
  IF NOT FOUND THEN
    INSERT INTO public.kpi_metrics(business_id,metric_key,current_value,sample_size,confidence,period_start,period_end,last_calculated_at,data_source,as_of)
    VALUES(p_business_id,'headcount',n,n,CASE WHEN n >= 10 THEN 'high' WHEN n >= 3 THEN 'medium' WHEN n >= 1 THEN 'low' ELSE 'insufficient' END,current_date,current_date,now(),'staff',now());
  END IF;
  RETURN QUERY SELECT 'headcount'::text,'ok'::text,n;
END;
$function$;

REVOKE ALL ON FUNCTION public.refresh_business_metrics(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.refresh_business_metrics(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.refresh_all_business_metrics()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE v_n integer := 0; b uuid;
BEGIN
  FOR b IN SELECT DISTINCT s.business_id FROM public.staff s LOOP
    BEGIN
      PERFORM public.refresh_business_metrics(b);
      BEGIN PERFORM public.sync_kr_from_metric(b); EXCEPTION WHEN OTHERS THEN NULL; END;
      v_n := v_n + 1;
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END LOOP;
  RETURN v_n;
END;
$function$;

DO $$ BEGIN PERFORM cron.unschedule('avenize-refresh-metrics'); EXCEPTION WHEN OTHERS THEN NULL; END $$;
SELECT cron.schedule('avenize-refresh-metrics','*/15 * * * *',$job$ SELECT public.refresh_all_business_metrics(); $job$)
WHERE NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname='avenize-refresh-metrics');

DO $$ BEGIN PERFORM cron.unschedule('avenize-business-health'); EXCEPTION WHEN OTHERS THEN NULL; END $$;
SELECT cron.schedule('avenize-business-health','2,17,32,47 * * * *',$job$ SELECT public.compute_all_business_health(); $job$)
WHERE NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname='avenize-business-health');

DO $$ BEGIN PERFORM cron.unschedule('avenize-data-quality-scan'); EXCEPTION WHEN OTHERS THEN NULL; END $$;
SELECT cron.schedule('avenize-data-quality-scan','0 * * * *',$job$ SELECT public.scan_all_business_data_quality(); $job$)
WHERE NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname='avenize-data-quality-scan');

DO $$ BEGIN PERFORM cron.unschedule('avenize-recommendation-rules'); EXCEPTION WHEN OTHERS THEN NULL; END $$;
SELECT cron.schedule('avenize-recommendation-rules','5 * * * *',$job$ SELECT public.run_all_recommendation_rules(); $job$)
WHERE NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname='avenize-recommendation-rules');

DO $$ BEGIN PERFORM cron.unschedule('avenize-detect-customer-inactive'); EXCEPTION WHEN OTHERS THEN NULL; END $$;
SELECT cron.schedule('avenize-detect-customer-inactive','0 2 * * *',$job$ SELECT public.detect_customer_inactive_all(90); $job$)
WHERE NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname='avenize-detect-customer-inactive');
