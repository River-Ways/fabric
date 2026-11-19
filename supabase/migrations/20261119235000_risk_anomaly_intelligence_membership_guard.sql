-- Restrict canonical risk-anomaly intelligence to the caller's business.
-- The original SECURITY DEFINER function in 063 did not check membership.
-- Keep the canonical output and calculations unchanged.
CREATE OR REPLACE FUNCTION public.risk_anomaly_intelligence(p_business_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_dup_invoices JSONB;
  v_concentration JSONB;
  v_anomalies JSONB;
BEGIN
  -- Do not depend on is_business_member(): its final definition is in
  -- zz_rpc_role_authorization_closure.sql, which runs after timestamped
  -- migrations. Authenticated callers must resolve to staff in this business.
  IF COALESCE(
       NULLIF(current_setting('request.jwt.claims', true), ''),
       '{}'
     )::jsonb->>'sub' IS NOT NULL
     AND NOT EXISTS (
       SELECT 1
       FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business'
      USING ERRCODE = '42501';
  END IF;

  -- Duplicate invoice amounts for a verified CRM contact.
  SELECT COALESCE(
    jsonb_agg(jsonb_build_object(
      'total', total,
      'contact_id', contact_id,
      'count', cnt
    )),
    '[]'::JSONB
  )
  INTO v_dup_invoices
  FROM (
    SELECT total, contact_id, count(*) AS cnt
    FROM public.invoices
    WHERE business_id = p_business_id
    GROUP BY total, contact_id
    HAVING count(*) > 1
  ) d;

  -- Customer concentration uses explicit contact_id links only.
  SELECT COALESCE(
    jsonb_agg(jsonb_build_object(
      'contact_id', contact_id,
      'share_pct', round(share * 100, 1)
    )),
    '[]'::JSONB
  )
  INTO v_concentration
  FROM (
    SELECT contact_id,
           sum(total) / NULLIF(sum(sum(total)) OVER (), 0) AS share
    FROM public.invoices
    WHERE business_id = p_business_id
      AND contact_id IS NOT NULL
    GROUP BY contact_id
  ) c
  WHERE share > 0.5;

  v_anomalies := '[]'::JSONB;
  IF jsonb_array_length(v_dup_invoices) > 0 THEN
    v_anomalies := v_anomalies || jsonb_build_object(
      'type', 'duplicate_invoice_amounts',
      'detail', v_dup_invoices,
      'severity', 'warning'
    );
  END IF;
  IF jsonb_array_length(v_concentration) > 0 THEN
    v_anomalies := v_anomalies || jsonb_build_object(
      'type', 'customer_concentration',
      'detail', v_concentration,
      'severity', 'warning'
    );
  END IF;

  RETURN jsonb_build_object(
    'anomalies', v_anomalies,
    'count', jsonb_array_length(v_anomalies),
    'note', 'Patterns flagged for investigation only; not accusations of wrongdoing.',
    'type', 'INFERENCE'
  );
END;
$function$;

-- Preserve the authenticated read surface used by the Intelligence Hub.
GRANT EXECUTE ON FUNCTION public.risk_anomaly_intelligence(UUID) TO authenticated;
