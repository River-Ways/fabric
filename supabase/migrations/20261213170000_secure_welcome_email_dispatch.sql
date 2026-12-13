-- Queue welcome mail only for the authenticated, email-confirmed member.
-- The recipient and business are derived from auth.uid(); callers cannot
-- choose arbitrary recipients or inject HTML into the transactional template.

CREATE TABLE IF NOT EXISTS public.welcome_email_dispatches (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email_event_id uuid NOT NULL REFERENCES public.email_events(id) ON DELETE CASCADE,
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.welcome_email_dispatches ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.welcome_email_dispatches FROM PUBLIC, anon, authenticated;

INSERT INTO public.transactional_email_templates (
  key, subject, body_html, body_text, active
) VALUES (
  'welcome',
  'Welcome to Avenize, {{firstNameText}}!',
  '<!doctype html><html><body style="font-family:Arial,sans-serif;color:#202124"><h1>Welcome to Avenize</h1><p>Hi {{firstNameHtml}},</p><p>Your Avenize workspace is ready. {{#businessNameHtml}}You are joining <strong>{{businessNameHtml}}</strong>.{{/businessNameHtml}}</p><p>Open your workspace: <a href="{{appUrl}}">{{appUrl}}</a></p><p>Need help? Reply to this email and our team will help.</p></body></html>',
  'Welcome to Avenize, {{firstNameText}}!\n\nYour Avenize workspace is ready. {{#businessNameText}}You are joining {{businessNameText}}.{{/businessNameText}}\n\nOpen your workspace: {{appUrl}}\n\nNeed help? Reply to this email and our team will help.',
  true
)
ON CONFLICT (key) DO UPDATE
SET subject = EXCLUDED.subject,
    body_html = EXCLUDED.body_html,
    body_text = EXCLUDED.body_text,
    active = true;

CREATE OR REPLACE FUNCTION public.enqueue_welcome_email()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_email text;
  v_email_confirmed_at timestamptz;
  v_full_name text;
  v_first_name text;
  v_business_id uuid;
  v_business_name text;
  v_event_id uuid;
  v_existing_event_id uuid;
  v_first_name_html text;
  v_business_name_html text;
BEGIN
  IF v_user_id IS NULL THEN
    RETURN jsonb_build_object('error', 'not_authenticated');
  END IF;

  -- Serialize concurrent requests for the same user before checking the
  -- idempotency record and inserting the email event.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

  SELECT u.email, u.email_confirmed_at, u.raw_user_meta_data ->> 'full_name'
    INTO v_email, v_email_confirmed_at, v_full_name
  FROM auth.users AS u
  WHERE u.id = v_user_id;

  IF NOT FOUND OR v_email IS NULL THEN
    RETURN jsonb_build_object('error', 'account_not_found');
  END IF;
  IF v_email_confirmed_at IS NULL THEN
    RETURN jsonb_build_object('error', 'email_not_confirmed');
  END IF;

  SELECT st.business_id, b.name
    INTO v_business_id, v_business_name
  FROM public.staff AS st
  JOIN public.businesses AS b ON b.id = st.business_id
  WHERE st.user_id = v_user_id
    AND COALESCE(st.active, true)
    AND COALESCE(st.is_active, true)
  ORDER BY st.id
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'active_business_membership_required');
  END IF;

  SELECT d.email_event_id INTO v_existing_event_id
  FROM public.welcome_email_dispatches AS d
  WHERE d.user_id = v_user_id;

  IF FOUND THEN
    RETURN jsonb_build_object(
      'ok', true,
      'status', 'already_queued',
      'email_event_id', v_existing_event_id
    );
  END IF;

  v_first_name := left(regexp_replace(split_part(btrim(COALESCE(NULLIF(v_full_name, ''), 'there')), ' ', 1), '[[:cntrl:]]', '', 'g'), 80);
  v_business_name := left(regexp_replace(COALESCE(v_business_name, ''), '[[:cntrl:]]', '', 'g'), 160);
  v_first_name_html := replace(replace(replace(replace(replace(v_first_name, '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;'), '''', '&#39;');
  v_business_name_html := replace(replace(replace(replace(replace(COALESCE(v_business_name, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;'), '''', '&#39;');
  v_event_id := gen_random_uuid();

  INSERT INTO public.email_events (
    id, business_id, recipient, template, subject, payload, status
  ) VALUES (
    v_event_id,
    v_business_id,
    lower(btrim(v_email)),
    'welcome',
    NULL,
    jsonb_build_object(
      'firstNameText', v_first_name,
      'firstNameHtml', v_first_name_html,
      'businessNameText', COALESCE(v_business_name, ''),
      'businessNameHtml', v_business_name_html,
      'appUrl', 'https://app.avenize.com'
    ),
    'queued'
  );

  INSERT INTO public.welcome_email_dispatches (user_id, email_event_id, business_id)
  VALUES (v_user_id, v_event_id, v_business_id);

  RETURN jsonb_build_object('ok', true, 'status', 'queued', 'email_event_id', v_event_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.enqueue_welcome_email() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.enqueue_welcome_email() TO authenticated;

DO $verify$
BEGIN
  IF has_function_privilege('anon', 'public.enqueue_welcome_email()', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous callers must not enqueue welcome emails';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.enqueue_welcome_email()', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated users must be able to request their own welcome email';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.transactional_email_templates
    WHERE key = 'welcome' AND active IS TRUE
  ) THEN
    RAISE EXCEPTION 'the safe welcome template must be active';
  END IF;
END
$verify$;

NOTIFY pgrst, 'reload schema';
