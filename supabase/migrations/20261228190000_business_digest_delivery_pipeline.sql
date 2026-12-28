-- Avenize business digest delivery pipeline.
-- Compose real business facts, require explicit per-cadence opt-in, enqueue
-- through the canonical email_events ledger, and distinguish queued/sent/delivered.
BEGIN;

ALTER TABLE public.notification_preferences
  ADD COLUMN IF NOT EXISTS email_daily_digest boolean NOT NULL DEFAULT false;
ALTER TABLE public.notification_preferences
  ALTER COLUMN email_weekly_digest SET DEFAULT false;

ALTER TABLE public.business_digest_log
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS email_event_id uuid REFERENCES public.email_events(id) ON DELETE SET NULL;
ALTER TABLE public.business_digest_log
  ALTER COLUMN sent_at DROP NOT NULL,
  ALTER COLUMN sent_at DROP DEFAULT,
  ALTER COLUMN delivery_status SET DEFAULT 'queued';

-- Historical rows were written as "sent" before an email event existed.
-- Their actual provider outcome cannot be reconstructed from this ledger.
UPDATE public.business_digest_log
   SET delivery_status = 'unverified', sent_at = NULL
 WHERE delivery_status = 'sent' AND email_event_id IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS business_digest_log_email_event_uidx
  ON public.business_digest_log(email_event_id) WHERE email_event_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS business_digest_log_cadence_idx
  ON public.business_digest_log(business_id, digest_type, created_at DESC);

INSERT INTO public.transactional_email_templates (key, subject, body_html, body_text, category, active)
VALUES (
  'business_digest',
  '{{digest_label}} from {{business_name}}',
  '<h1>{{digest_label}}</h1><p>{{business_name}}</p><div>{{digest_summary_html}}</div><p><a href="{{app_url}}">Open your Avenize workspace</a></p>',
  '{{digest_label}} — {{business_name}}' || E'\n\n' || '{{digest_summary_text}}' || E'\n\n' || 'Open your Avenize workspace: {{app_url}}',
  'digest',
  true
)
ON CONFLICT (key) DO UPDATE SET
  subject = EXCLUDED.subject,
  body_html = EXCLUDED.body_html,
  body_text = EXCLUDED.body_text,
  category = EXCLUDED.category,
  active = true;

CREATE OR REPLACE FUNCTION public.send_business_digest(
  p_business_id uuid,
  p_digest_type text DEFAULT 'daily'
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
DECLARE
  v_staff record;
  v_owner record;
  v_digest jsonb;
  v_preferences record;
  v_log_id uuid;
  v_email_event_id uuid;
  v_business_name text;
  v_summary_text text;
  v_summary_html text;
  v_digest_label text;
  v_is_service boolean := COALESCE(current_setting('request.jwt.claim.role', true), '') = 'service_role';
  v_last_queued timestamptz;
BEGIN
  IF p_digest_type NOT IN ('daily', 'weekly') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_DIGEST_TYPE');
  END IF;

  IF v_is_service THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.staff s
       WHERE s.business_id = p_business_id AND s.role = 'owner'
         AND COALESCE(s.is_active, s.active, true) = true
    ) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'OWNER_NOT_FOUND');
    END IF;
  ELSE
    SELECT * INTO v_staff FROM public.get_current_staff()
     WHERE business_id = p_business_id LIMIT 1;
    IF NOT FOUND OR v_staff.role NOT IN ('owner', 'admin') THEN
      RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
    END IF;
  END IF;

  -- Serialize cadence checks so concurrent dashboard/cron calls cannot queue
  -- duplicate digests for the same business and cadence.
  PERFORM pg_advisory_xact_lock(hashtextextended(p_business_id::text || ':' || p_digest_type, 0));

  SELECT s.user_id, u.email, s.name
    INTO v_owner
    FROM public.staff s
    JOIN auth.users u ON u.id = s.user_id
   WHERE s.business_id = p_business_id
     AND s.role = 'owner'
     AND COALESCE(s.is_active, s.active, true) = true
   ORDER BY s.created_at ASC
   LIMIT 1;

  IF v_owner.user_id IS NULL OR v_owner.email IS NULL THEN
    RETURN jsonb_build_object('ok', true, 'skipped', 'owner_email_unavailable');
  END IF;

  SELECT np.email_daily_digest, np.email_weekly_digest
    INTO v_preferences
    FROM public.notification_preferences np
   WHERE np.user_id = v_owner.user_id;

  IF NOT FOUND
     OR (p_digest_type = 'daily' AND COALESCE(v_preferences.email_daily_digest, false) = false)
     OR (p_digest_type = 'weekly' AND COALESCE(v_preferences.email_weekly_digest, false) = false) THEN
    RETURN jsonb_build_object('ok', true, 'skipped', 'not_opted_in');
  END IF;

  SELECT max(created_at) INTO v_last_queued
    FROM public.business_digest_log
   WHERE business_id = p_business_id
     AND digest_type = p_digest_type
     AND delivery_status IN ('queued', 'processing', 'sent', 'delivered', 'opened');

  IF v_last_queued IS NOT NULL
     AND ((p_digest_type = 'daily' AND v_last_queued > now() - interval '20 hours')
       OR (p_digest_type = 'weekly' AND v_last_queued > now() - interval '6 days')) THEN
    RETURN jsonb_build_object('ok', true, 'skipped', 'recently_queued', 'last_queued', v_last_queued);
  END IF;

  v_digest := public.compose_business_digest(p_business_id, p_digest_type);
  IF COALESCE((v_digest->>'authorized')::boolean, false) = false THEN
    -- The service scheduler is authorized here; compose_business_digest's
    -- owner check is bypassed only for the service-role claim.
    IF NOT v_is_service THEN
      RETURN v_digest;
    END IF;
  END IF;

  SELECT COALESCE(b.name, 'Your business') INTO v_business_name
    FROM public.businesses b WHERE b.id = p_business_id;
  v_business_name := COALESCE(v_business_name, 'Your business');
  v_digest_label := CASE WHEN p_digest_type = 'daily' THEN 'Your daily business summary' ELSE 'Your weekly business summary' END;

  SELECT COALESCE(string_agg(line->>'text', E'\n' ORDER BY ord), 'No new business updates.')
    INTO v_summary_text
    FROM jsonb_array_elements(COALESCE(v_digest->'lines', '[]'::jsonb)) WITH ORDINALITY AS item(line, ord);

  -- Escape all database-derived text before inserting it into the HTML template.
  v_summary_html := replace(replace(replace(COALESCE(v_summary_text, 'No new business updates.'), '&', '&amp;'), '<', '&lt;'), '>', '&gt;');
  v_summary_html := replace(v_summary_html, E'\n', '<br>');

  INSERT INTO public.business_digest_log (
    business_id, digest_type, recipient_user_id, summary, delivery_status, sent_at
  ) VALUES (
    p_business_id, p_digest_type, v_owner.user_id, v_digest, 'queued', NULL
  ) RETURNING id INTO v_log_id;

  v_email_event_id := public.queue_email(
    p_business_id,
    'business_digest',
    v_owner.email,
    jsonb_build_object(
      'business_name', v_business_name,
      'digest_label', v_digest_label,
      'digest_summary_html', v_summary_html,
      'digest_summary_text', COALESCE(v_summary_text, 'No new business updates.'),
      'app_url', 'https://app.avenize.com',
      'digest_log_id', v_log_id
    ),
    v_owner.user_id
  );

  IF v_email_event_id IS NULL THEN
    UPDATE public.business_digest_log
       SET delivery_status = 'failed', error = 'Digest email template unavailable'
     WHERE id = v_log_id;
    RETURN jsonb_build_object('ok', false, 'error', 'DIGEST_EMAIL_QUEUE_FAILED', 'log_id', v_log_id);
  END IF;

  UPDATE public.business_digest_log
     SET email_event_id = v_email_event_id
   WHERE id = v_log_id;

  RETURN jsonb_build_object('ok', true, 'queued', true, 'log_id', v_log_id, 'email_event_id', v_email_event_id);
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'send_business_digest failed: %', SQLERRM;
  RETURN jsonb_build_object('ok', false, 'error', 'DIGEST_QUEUE_FAILED');
END;
$function$;

-- The composer must also support the trusted service scheduler. Authenticated
-- callers remain owner/admin and tenant-membership gated.
CREATE OR REPLACE FUNCTION public.compose_business_digest(
  p_business_id uuid,
  p_digest_type text DEFAULT 'daily'
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
DECLARE
  v_staff record;
  v_is_service boolean := COALESCE(current_setting('request.jwt.claim.role', true), '') = 'service_role';
BEGIN
  IF v_is_service THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.staff s
       WHERE s.business_id = p_business_id AND s.role = 'owner'
         AND COALESCE(s.is_active, s.active, true) = true
    ) THEN
      RETURN jsonb_build_object('authorized', false, 'error', 'OWNER_NOT_FOUND');
    END IF;
    -- Run the canonical composer with the owner's membership context supplied
    -- by the service-only scheduled RPC below.
    RETURN public.compose_business_digest_for_delivery(p_business_id, p_digest_type);
  END IF;

  SELECT * INTO v_staff FROM public.get_current_staff()
   WHERE business_id = p_business_id LIMIT 1;
  IF NOT FOUND OR v_staff.role NOT IN ('owner', 'admin') THEN
    RETURN jsonb_build_object('authorized', false);
  END IF;
  RETURN public.compose_business_digest_for_delivery(p_business_id, p_digest_type);
END;
$function$;

-- Preserve the existing full composer body under an internal name so both
-- authenticated owners and the trusted scheduler use identical calculations.
