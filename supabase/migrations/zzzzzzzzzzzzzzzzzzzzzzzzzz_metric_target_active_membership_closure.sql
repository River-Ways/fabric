-- Close the active-membership authorization gap in metric target writers.
--
-- The original target RPCs queried public.staff directly for owner/admin role.
-- That bypassed get_current_staff(), the canonical resolver that excludes
-- deactivated memberships. A caller with a stale owner row could therefore
-- still change or clear metric targets after deactivation.
--
-- Keep the public signatures and response contracts unchanged. Resolve the
-- privileged membership only through get_current_staff() for both writers.

CREATE OR REPLACE FUNCTION public.set_metric_target(
  p_metric_key text,
  p_target_value numeric,
  p_business_id uuid DEFAULT NULL,
  p_target_date date DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business uuid;
  v_staff_id uuid;
  v_rows integer := 0;
  v_target_date date;
BEGIN
  IF p_metric_key IS NULL OR length(btrim(p_metric_key)) = 0 THEN
    RAISE EXCEPTION USING errcode = '22023', message = 'METRIC_KEY_REQUIRED';
  END IF;
  IF p_target_value IS NULL OR p_target_value <= 0 THEN
    RAISE EXCEPTION USING errcode = '22023', message = 'TARGET_MUST_BE_POSITIVE';
  END IF;

  v_business := p_business_id;
  IF v_business IS NULL THEN
    SELECT cs.business_id INTO v_business
    FROM public.get_current_staff() cs
    ORDER BY cs.id
    LIMIT 1;
  END IF;
  IF v_business IS NULL THEN
    RAISE EXCEPTION USING errcode = '42501', message = 'NOT_PERMITTED';
  END IF;

  SELECT cs.id INTO v_staff_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_business
    AND cs.role IN ('owner', 'admin')
  LIMIT 1;
  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION USING errcode = '42501', message = 'NOT_PERMITTED';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.metric_definitions d WHERE d.key = p_metric_key
  ) THEN
    RAISE EXCEPTION USING errcode = '22023', message = 'UNKNOWN_METRIC';
  END IF;

  v_target_date := coalesce(p_target_date, current_date);
  UPDATE public.kpi_metrics
  SET target_value = p_target_value
  WHERE business_id = v_business AND metric_key = p_metric_key;
  GET DIAGNOSTICS v_rows = ROW_COUNT;

  IF v_rows = 0 THEN
    INSERT INTO public.kpi_metrics(
      business_id, metric_key, current_value, target_value,
      period_start, period_end, data_source, source_detail
    )
    SELECT v_business, d.key, NULL, p_target_value,
           date_trunc('month', current_date)::date,
           date_trunc('month', current_date)::date,
           d.sources::text,
           jsonb_build_object('target_only', true, 'target_date', v_target_date)
    FROM public.metric_definitions d
    WHERE d.key = p_metric_key;
    v_rows := 1;
  END IF;

  RETURN jsonb_build_object(
    'ok', true, 'business_id', v_business, 'metric_key', p_metric_key,
    'target_value', p_target_value, 'target_date', v_target_date,
    'rows_updated', v_rows
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.clear_metric_target(
  p_metric_key text,
  p_business_id uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business uuid;
  v_staff_id uuid;
  v_rows integer := 0;
BEGIN
  IF p_metric_key IS NULL OR length(btrim(p_metric_key)) = 0 THEN
    RAISE EXCEPTION USING errcode = '22023', message = 'METRIC_KEY_REQUIRED';
  END IF;

  v_business := p_business_id;
  IF v_business IS NULL THEN
    SELECT cs.business_id INTO v_business
    FROM public.get_current_staff() cs
    ORDER BY cs.id
    LIMIT 1;
  END IF;
  IF v_business IS NULL THEN
    RAISE EXCEPTION USING errcode = '42501', message = 'NOT_PERMITTED';
  END IF;

  SELECT cs.id INTO v_staff_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_business
    AND cs.role IN ('owner', 'admin')
  LIMIT 1;
  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION USING errcode = '42501', message = 'NOT_PERMITTED';
  END IF;

  UPDATE public.kpi_metrics
  SET target_value = NULL
  WHERE business_id = v_business AND metric_key = p_metric_key;
  GET DIAGNOSTICS v_rows = ROW_COUNT;

  RETURN jsonb_build_object(
    'ok', true, 'business_id', v_business, 'metric_key', p_metric_key,
    'rows_cleared', v_rows
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.set_metric_target(text, numeric, uuid, date) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.clear_metric_target(text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_metric_target(text, numeric, uuid, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.clear_metric_target(text, uuid) TO authenticated;

COMMENT ON FUNCTION public.set_metric_target(text, numeric, uuid, date) IS
'Owner/admin target writer. Authorization is resolved through active get_current_staff membership.';
COMMENT ON FUNCTION public.clear_metric_target(text, uuid) IS
'Owner/admin target clearer. Authorization is resolved through active get_current_staff membership.';

DO $verify$
DECLARE
  v_set_def text;
  v_clear_def text;
BEGIN
  SELECT pg_get_functiondef(
    'public.set_metric_target(text,numeric,uuid,date)'::regprocedure
  ) INTO v_set_def;
  SELECT pg_get_functiondef(
    'public.clear_metric_target(text,uuid)'::regprocedure
  ) INTO v_clear_def;

  IF position('get_current_staff' IN v_set_def) = 0
     OR position('FROM public.staff' IN v_set_def) > 0 THEN
    RAISE EXCEPTION 'set_metric_target does not use canonical active membership';
  END IF;
  IF position('get_current_staff' IN v_clear_def) = 0
     OR position('FROM public.staff' IN v_clear_def) > 0 THEN
    RAISE EXCEPTION 'clear_metric_target does not use canonical active membership';
  END IF;
END
$verify$;
