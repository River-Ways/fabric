-- Customer One: seed the canonical welcome template and authenticate event fan-out.
--
-- The deployed email-service accepts either the service-role bearer token or
-- EMAIL_SERVICE_CRON_SECRET via x-cron-secret. The previous fan-out depended on
-- app.avenize_service_key, which is not configured in the production database.
-- The same email_service_cron_secret must be configured in Vault and as the
-- EMAIL_SERVICE_CRON_SECRET Edge Function secret before delivery can occur.
-- Until then, the event remains queued and the recovery job remains fail-closed.

INSERT INTO public.transactional_email_templates
  (key, subject, body_html, body_text, active)
VALUES
  (
    'welcome',
    'Welcome to Avenize — your workspace is ready',
    '<h1>Welcome, {{name_html}}</h1><p>Your Avenize workspace <strong>{{business_name_html}}</strong> is ready.</p><p>Open your workspace to see what matters, understand what is connected, and move the business forward.</p><p><a href="{{app_url}}">Open your Avenize workspace</a></p>',
    'Welcome, {{name}}. Your Avenize workspace {{business_name}} is ready. Open your workspace: {{app_url}}',
    true
  )
ON CONFLICT (key) DO UPDATE
SET subject = EXCLUDED.subject,
    body_html = EXCLUDED.body_html,
    body_text = EXCLUDED.body_text,
    active = true;

CREATE OR REPLACE FUNCTION public.fanout_email_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_edge_url text;
  v_cron_secret text;
BEGIN
  IF NEW.status = 'queued' THEN
    SELECT NULLIF(decrypted_secret, '')
      INTO v_cron_secret
      FROM vault.decrypted_secrets
     WHERE name = 'email_service_cron_secret'
     LIMIT 1;

    -- Missing secret is an intentional no-send state. The queued row remains
    -- recoverable once the operator configures the Vault + Edge Function secret.
    IF v_cron_secret IS NULL THEN
      RETURN NEW;
    END IF;

    v_edge_url := COALESCE(
      current_setting('app.avenize_edge_url', true),
      'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/email-service'
    );

    PERFORM net.http_post(
      url := v_edge_url,
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-cron-secret', v_cron_secret
      ),
      body := jsonb_build_object(
        'action', 'send',
        'emailEventId', NEW.id
      )
    );
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$function$;
