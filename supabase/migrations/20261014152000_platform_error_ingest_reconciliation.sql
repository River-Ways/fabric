-- Restore safe frontend error ingestion after authenticated RPC lockdown.
-- The prior hardening correctly removed direct access from RPCs without caller
-- checks. This RPC is explicitly scoped, rate-limited, and writes only to the
-- platform error feed; the table remains inaccessible to browser roles.

BEGIN;

CREATE TABLE IF NOT EXISTS public.platform_error_ingest_limits (
  reporter_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  window_started_at timestamptz NOT NULL DEFAULT now(),
  event_count integer NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.platform_error_ingest_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.platform_error_ingest_limits FROM PUBLIC, anon, authenticated;

-- platform_error_events is created with "RLS denies all direct client access"
-- as its documented contract (20260818120000_platform_ops_dashboard.sql), but
-- 998_create_all_missing_tables.sql then blanket-grants SELECT/INSERT/UPDATE/
-- DELETE to authenticated. The deny-all policy is still the effective control
-- (verified: an authenticated caller sees zero rows), so this is defence in
-- depth -- but the grant contradicts the contract and is one policy edit away
-- from becoming a real leak. All legitimate writes go through the SECURITY
-- DEFINER log_platform_error above, and reads go through the platform-admin
-- gated platform_ops() RPC, so no browser role needs a table privilege.
REVOKE ALL ON TABLE public.platform_error_events FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.log_platform_error(
  p_source text,
  p_severity text DEFAULT 'error',
  p_message text DEFAULT NULL,
  p_source_detail text DEFAULT NULL,
  p_business_id uuid DEFAULT NULL,
  p_stack text DEFAULT NULL,
  p_client_event_id uuid DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_count integer;
BEGIN
  -- Error reporting is best-effort and must never break the app.
  BEGIN
    -- Match the live table's check constraints before attempting the insert.
    IF COALESCE(p_source, '') NOT IN ('frontend', 'edge-function', 'rpc', 'auth', 'automation', 'webhook', 'integration')
       OR COALESCE(p_severity, 'error') NOT IN ('info', 'warning', 'error', 'critical') THEN
      RETURN;
    END IF;

    IF v_user_id IS NULL THEN
      -- Trusted server-side callers may use the service-role JWT. Anonymous
      -- browser calls must not be able to write to the platform incident feed.
      IF COALESCE(auth.role(), '') <> 'service_role' THEN
        RETURN;
      END IF;
    ELSE
      -- Browser clients may report frontend failures, but cannot manufacture
      -- server-side incidents or elevate a report to "critical".
      IF p_source <> 'frontend' OR COALESCE(p_severity, 'error') = 'critical' THEN
        RETURN;
      END IF;

      -- Never allow a tenant member to attribute an error to another tenant.
      IF p_business_id IS NOT NULL AND NOT EXISTS (
        SELECT 1
        FROM public.staff s
        WHERE s.user_id = v_user_id
          AND s.business_id = p_business_id
      ) THEN
        RETURN;
      END IF;

      -- Bound abuse from a faulty client or a caller attempting to flood ops.
      INSERT INTO public.platform_error_ingest_limits
        (reporter_id, window_started_at, event_count, updated_at)
      VALUES (v_user_id, now(), 1, now())
      ON CONFLICT (reporter_id) DO UPDATE
      SET window_started_at = CASE
            WHEN public.platform_error_ingest_limits.window_started_at < now() - interval '1 minute'
            THEN now()
            ELSE public.platform_error_ingest_limits.window_started_at
          END,
          event_count = CASE
            WHEN public.platform_error_ingest_limits.window_started_at < now() - interval '1 minute'
            THEN 1
            ELSE public.platform_error_ingest_limits.event_count + 1
          END,
          updated_at = now()
      RETURNING event_count INTO v_count;

      IF v_count > 30 THEN
        RETURN;
      END IF;
    END IF;

    INSERT INTO public.platform_error_events
      (source, source_detail, severity, message, stack, business_id, client_event_id)
    VALUES
      (p_source, left(p_source_detail, 500), COALESCE(p_severity, 'error'),
       left(COALESCE(p_message, '(no message)'), 1000), left(p_stack, 4000),
       p_business_id, p_client_event_id)
    ON CONFLICT (client_event_id) WHERE client_event_id IS NOT NULL
    DO NOTHING;
  EXCEPTION WHEN OTHERS THEN
    RETURN;
  END;
END;
$$;

REVOKE ALL ON FUNCTION public.log_platform_error(text, text, text, text, uuid, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.log_platform_error(text, text, text, text, uuid, text, uuid) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';

COMMIT;
