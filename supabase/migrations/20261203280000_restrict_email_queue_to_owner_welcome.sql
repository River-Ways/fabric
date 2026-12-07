-- Customer One: browser clients may enqueue only the welcome event for
-- their own verified owner identity. Generic queue_email remains available to
-- trusted service-role callers and lifecycle SECURITY DEFINER functions only.
REVOKE ALL ON FUNCTION public.queue_email(uuid, text, text, jsonb, uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.queue_email(uuid, text, text, jsonb, uuid)
  TO service_role;

-- One owner welcome per business/user. The unique index makes the queue operation
-- idempotent even when onboarding callbacks race or are retried.
CREATE UNIQUE INDEX IF NOT EXISTS email_events_one_welcome_per_owner_business
  ON public.email_events (business_id, user_id)
  WHERE template = 'welcome' AND user_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.queue_owner_welcome_email()
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_email text;
  v_business_id uuid;
  v_business_name text;
  v_name text;
  v_name_html text;
  v_business_name_html text;
  v_subject text;
  v_event_id uuid;
  v_existing_event_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '42501';
  END IF;

  SELECT u.email
    INTO v_email
    FROM auth.users AS u
   WHERE u.id = v_user_id
     AND u.email_confirmed_at IS NOT NULL;

  IF v_email IS NULL OR position('@' IN v_email) = 0 THEN
    RETURN NULL;
  END IF;

  SELECT current_membership.business_id,
         b.name,
         COALESCE(NULLIF(btrim(staff.full_name), ''), NULLIF(btrim(staff.name), ''), split_part(v_email, '@', 1))
    INTO v_business_id, v_business_name, v_name
    FROM public.get_current_staff() AS current_membership
    JOIN public.staff AS staff ON staff.id = current_membership.id
    JOIN public.businesses AS b ON b.id = current_membership.business_id
   WHERE staff.user_id = v_user_id
     AND lower(current_membership.role) = 'owner'
   ORDER BY staff.created_at ASC
   LIMIT 1;

  IF v_business_id IS NULL OR v_business_name IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT t.subject
    INTO v_subject
    FROM public.transactional_email_templates AS t
   WHERE t.key = 'welcome'
     AND t.active IS TRUE;

  IF v_subject IS NULL THEN
    RETURN NULL;
  END IF;

  -- Prevent repeated browser calls and concurrent retries from generating
  -- multiple welcome emails for the same owner/workspace.
  PERFORM pg_advisory_xact_lock(
    hashtextextended(v_business_id::text || ':' || v_user_id::text || ':welcome', 0)
  );

  SELECT e.id
    INTO v_existing_event_id
    FROM public.email_events AS e
   WHERE e.business_id = v_business_id
     AND e.user_id = v_user_id
     AND e.template = 'welcome'
   ORDER BY e.created_at ASC
   LIMIT 1;

  IF v_existing_event_id IS NOT NULL THEN
    RETURN v_existing_event_id;
  END IF;

  v_name_html := replace(replace(replace(replace(replace(v_name, '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;'), '''', '&#39;');
  v_business_name_html := replace(replace(replace(replace(replace(v_business_name, '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;'), '''', '&#39;');

  INSERT INTO public.email_events (
    business_id, user_id, template, recipient, subject, payload, status
  )
  VALUES (
    v_business_id,
    v_user_id,
    'welcome',
    v_email,
    v_subject,
    jsonb_build_object(
      'name', v_name,
      'name_html', v_name_html,
      'business_name', v_business_name,
      'business_name_html', v_business_name_html,
      'app_url', 'https://app.avenize.com/app'
    ),
    'queued'
  )
  ON CONFLICT DO NOTHING
  RETURNING id INTO v_event_id;

  IF v_event_id IS NULL THEN
    SELECT e.id
      INTO v_event_id
      FROM public.email_events AS e
     WHERE e.business_id = v_business_id
       AND e.user_id = v_user_id
       AND e.template = 'welcome'
     ORDER BY e.created_at ASC
     LIMIT 1;
  END IF;

  RETURN v_event_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.queue_owner_welcome_email()
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.queue_owner_welcome_email()
  TO authenticated;

COMMENT ON FUNCTION public.queue_owner_welcome_email()
IS 'Queues only the authenticated, email-confirmed owner welcome event for the caller’s own active business membership. Recipient, user, tenant, template and payload are derived server-side.';
