-- Public website lead capture with platform-admin-only visibility.
-- Public writes are mediated by the platform-lead-capture Edge Function;
-- neither anon nor authenticated clients can read or directly write the table.

CREATE TABLE IF NOT EXISTS public.platform_lead_rate_limits (
  identifier text PRIMARY KEY,
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  last_attempted_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.platform_lead_rate_limits ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS platform_lead_rate_limits_no_client ON public.platform_lead_rate_limits;
CREATE POLICY platform_lead_rate_limits_no_client ON public.platform_lead_rate_limits
  FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);
REVOKE ALL ON TABLE public.platform_lead_rate_limits FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.platform_lead_rate_limits TO service_role;

CREATE TABLE IF NOT EXISTS public.platform_leads (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL UNIQUE,
  name text NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 120),
  email text NOT NULL CHECK (length(email) BETWEEN 3 AND 254),
  message text NOT NULL CHECK (length(trim(message)) BETWEEN 1 AND 2000),
  source text NOT NULL DEFAULT 'direct' CHECK (length(source) <= 500),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS platform_leads_created_at_idx
  ON public.platform_leads (created_at DESC);

ALTER TABLE public.platform_leads ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS platform_leads_no_client ON public.platform_leads;
CREATE POLICY platform_leads_no_client ON public.platform_leads
  FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

REVOKE ALL ON TABLE public.platform_leads FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.platform_leads TO service_role;

CREATE OR REPLACE FUNCTION public.consume_platform_lead_rate_limit(p_identifier text)
RETURNS TABLE(allowed boolean, attempts integer, retry_after integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_attempts integer;
  v_window_started_at timestamptz;
BEGIN
  IF p_identifier IS NULL OR length(p_identifier) < 16 OR length(p_identifier) > 128 THEN
    RETURN QUERY SELECT false, 0, 600;
    RETURN;
  END IF;

  INSERT INTO public.platform_lead_rate_limits(identifier, attempts, last_attempted_at)
  VALUES (p_identifier, 1, now())
  ON CONFLICT (identifier) DO UPDATE
    SET attempts = CASE
          WHEN public.platform_lead_rate_limits.last_attempted_at < now() - interval '10 minutes' THEN 1
          ELSE public.platform_lead_rate_limits.attempts + 1
        END,
        last_attempted_at = now()
  RETURNING platform_lead_rate_limits.attempts, platform_lead_rate_limits.last_attempted_at
  INTO v_attempts, v_window_started_at;

  RETURN QUERY SELECT v_attempts < 5, v_attempts,
    CASE WHEN v_attempts >= 5 THEN 600 ELSE 0 END;
END;
$function$;

REVOKE ALL ON FUNCTION public.consume_platform_lead_rate_limit(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_platform_lead_rate_limit(text) TO service_role;

CREATE OR REPLACE FUNCTION public.submit_platform_lead(
  p_request_id uuid,
  p_name text,
  p_email text,
  p_message text,
  p_source text DEFAULT 'direct'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_id uuid;
  v_name text := trim(coalesce(p_name, ''));
  v_email text := lower(trim(coalesce(p_email, '')));
  v_message text := trim(coalesce(p_message, ''));
  v_source text := left(regexp_replace(coalesce(nullif(trim(p_source), ''), 'direct'), '[[:cntrl:]]', ' ', 'g'), 500);
BEGIN
  IF p_request_id IS NULL
    OR length(v_name) NOT BETWEEN 1 AND 120
    OR length(v_email) NOT BETWEEN 3 AND 254
    OR v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
    OR length(v_message) NOT BETWEEN 1 AND 2000 THEN
    RAISE EXCEPTION 'Invalid lead submission' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.platform_leads(request_id, name, email, message, source)
  VALUES (p_request_id, v_name, v_email, v_message, v_source)
  ON CONFLICT (request_id) DO NOTHING;

  SELECT id INTO v_id FROM public.platform_leads WHERE request_id = p_request_id;
  RETURN v_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.submit_platform_lead(uuid,text,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.submit_platform_lead(uuid,text,text,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.riverways_list_platform_leads()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_leads jsonb;
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RETURN jsonb_build_object('authorized', false, 'leads', '[]'::jsonb);
  END IF;

  SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.created_at DESC), '[]'::jsonb)
  INTO v_leads
  FROM (
    SELECT id, name, email, message, source, created_at
    FROM public.platform_leads
    ORDER BY created_at DESC
    LIMIT 200
  ) t;

  RETURN jsonb_build_object('authorized', true, 'leads', v_leads);
END;
$function$;

REVOKE ALL ON FUNCTION public.riverways_list_platform_leads() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_list_platform_leads() TO authenticated;

COMMENT ON TABLE public.platform_leads IS
  'Website contact submissions. Direct client access denied; writes via platform-lead-capture and reads via Riverways-admin-gated RPC.';
