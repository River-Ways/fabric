-- Secure the canonical analytics writer after the legacy tenant-guard closure.
-- The closure's guard verified business membership but did not bind p_user_id
-- to auth.uid(), and it reintroduced overloads that made PostgREST resolution
-- ambiguous. Keep one authenticated, tenant- and actor-bound RPC.

DO $$
BEGIN
  IF to_regtype('public.event_category') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION IF EXISTS public.record_analytics_event(uuid, uuid, text, public.event_category, text, text, text, jsonb, integer, text)';
  END IF;
END $$;

DROP FUNCTION IF EXISTS public.record_analytics_event(uuid, uuid, text, text, jsonb, text, text);

CREATE OR REPLACE FUNCTION public.record_analytics_event(
  p_business_id UUID DEFAULT NULL,
  p_user_id UUID DEFAULT NULL,
  p_event_name TEXT DEFAULT NULL,
  p_category TEXT DEFAULT NULL,
  p_page TEXT DEFAULT NULL,
  p_component TEXT DEFAULT NULL,
  p_action TEXT DEFAULT NULL,
  p_metadata JSONB DEFAULT '{}'::jsonb,
  p_duration_ms INTEGER DEFAULT NULL,
  p_session_id TEXT DEFAULT NULL
)
RETURNS UUID
AS $function$
DECLARE
  v_event_id UUID;
  v_metadata_has_sensitive_key BOOLEAN;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  -- The client may report only events for the authenticated actor.
  IF p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'Analytics actor must match the authenticated user' USING ERRCODE = '42501';
  END IF;

  -- A user must be an active member of the exact business receiving the event.
  IF p_business_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = p_business_id
      AND COALESCE(s.is_active, s.active, true) = true
  ) THEN
    RAISE EXCEPTION 'Not authorized for analytics business' USING ERRCODE = '42501';
  END IF;

  IF p_event_name IS NULL OR length(p_event_name) = 0 OR length(p_event_name) > 128
     OR length(COALESCE(p_category, '')) > 64
     OR length(COALESCE(p_page, '')) > 512
     OR position('?' in COALESCE(p_page, '')) > 0
     OR position('#' in COALESCE(p_page, '')) > 0
     OR length(COALESCE(p_component, '')) > 128
     OR length(COALESCE(p_action, '')) > 128
     OR length(COALESCE(p_session_id, '')) > 128
     OR (p_duration_ms IS NOT NULL AND (p_duration_ms < 0 OR p_duration_ms > 3600000)) THEN
    RAISE EXCEPTION 'Invalid analytics event dimensions' USING ERRCODE = '22023';
  END IF;

  IF p_metadata IS NOT NULL AND (
    jsonb_typeof(p_metadata) <> 'object' OR pg_column_size(p_metadata) > 8192
  ) THEN
    RAISE EXCEPTION 'Analytics metadata must be a small JSON object' USING ERRCODE = '22023';
  END IF;

  -- Reject obvious sensitive field names recursively. Analytics must not be
  -- used as a shadow store for credentials, contact details, financial or
  -- health information, or message contents.
  WITH RECURSIVE metadata_nodes(value, key_name) AS (
    SELECT COALESCE(p_metadata, '{}'::jsonb), NULL::text
    UNION ALL
    SELECT child.value, child.key_name
    FROM metadata_nodes node
    CROSS JOIN LATERAL (
      SELECT entry.value, entry.key AS key_name
      FROM jsonb_each(
        CASE WHEN jsonb_typeof(node.value) = 'object' THEN node.value ELSE '{}'::jsonb END
      ) AS entry
      UNION ALL
      SELECT item.value, NULL::text AS key_name
      FROM jsonb_array_elements(
        CASE WHEN jsonb_typeof(node.value) = 'array' THEN node.value ELSE '[]'::jsonb END
      ) AS item(value)
    ) AS child
  )
  SELECT EXISTS (
    SELECT 1 FROM metadata_nodes
    WHERE (key_name ~* '(password|token|secret|email|phone|address|birth|medical|health|bank|account|card|ssn|nin|tax|salary|payroll|message|content|query|stack|note|description|name|cookie|authorization|user_id|staff_id|customer_id|business_id|ip_address)'
              AND regexp_replace(lower(key_name), '[^a-z0-9]', '', 'g') <> 'querylength')
       OR (jsonb_typeof(value) = 'string' AND (
         length(value #>> '{}') > 256
         OR value #>> '{}' ~* '[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}'
       ))
  ) INTO v_metadata_has_sensitive_key;

  IF v_metadata_has_sensitive_key THEN
    RAISE EXCEPTION 'Sensitive fields are not permitted in analytics metadata' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.analytics_events (
    business_id, user_id, event_name, category,
    page, component, action, metadata, duration_ms, session_id
  ) VALUES (
    p_business_id, auth.uid(), p_event_name, p_category,
    p_page, p_component, p_action, COALESCE(p_metadata, '{}'::jsonb), p_duration_ms, p_session_id
  )
  RETURNING id INTO v_event_id;

  RETURN v_event_id;
END;
$function$
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.record_analytics_event(uuid, uuid, text, text, text, text, text, jsonb, integer, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_analytics_event(uuid, uuid, text, text, text, text, text, jsonb, integer, text) TO authenticated;

COMMENT ON FUNCTION public.record_analytics_event(uuid, uuid, text, text, text, text, text, jsonb, integer, text) IS
  'Authenticated, actor-bound, tenant-scoped analytics writer. Rejects mismatched users, inactive/non-member businesses, oversized or sensitive-key metadata.';
