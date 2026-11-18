-- Financial automation actions must be idempotent across pg_net retries,
-- scheduler retries and repeated delivery of the same source event.
ALTER TABLE public.automation_runs
  ADD COLUMN IF NOT EXISTS idempotency_key text;

ALTER TABLE public.automation_runs
  DROP CONSTRAINT IF EXISTS automation_runs_status_check;
ALTER TABLE public.automation_runs
  ADD CONSTRAINT automation_runs_status_check
  CHECK (status IN ('running', 'success', 'failed', 'skipped'));

CREATE UNIQUE INDEX IF NOT EXISTS automation_runs_automation_idempotency_uidx
  ON public.automation_runs(automation_id, idempotency_key);

ALTER TABLE public.cashflow_entries
  ADD COLUMN IF NOT EXISTS source_automation_id uuid,
  ADD COLUMN IF NOT EXISTS source_event_key text;

CREATE UNIQUE INDEX IF NOT EXISTS cashflow_entries_automation_event_uidx
  ON public.cashflow_entries(source_automation_id, source_event_key);

CREATE OR REPLACE FUNCTION public.validate_cashflow_automation_source()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $function$
DECLARE
  v_automation_business_id uuid;
  v_automation_action_type text;
BEGIN
  IF NEW.source_automation_id IS NULL AND NEW.source_event_key IS NULL THEN
    RETURN NEW;
  END IF;

  IF NEW.source_automation_id IS NULL
     OR NEW.source_event_key IS NULL
     OR length(btrim(NEW.source_event_key)) = 0
     OR length(NEW.source_event_key) > 200 THEN
    RAISE EXCEPTION 'Automation cashflow source requires a bounded automation ID and event key'
      USING ERRCODE = '22023';
  END IF;

  SELECT a.business_id, a.action_type
    INTO v_automation_business_id, v_automation_action_type
  FROM public.automations a
  WHERE a.id = NEW.source_automation_id;

  IF v_automation_business_id IS NULL
     OR v_automation_business_id <> NEW.business_id
     OR v_automation_action_type IS DISTINCT FROM 'add_to_cashflow' THEN
    RAISE EXCEPTION 'Cashflow provenance must reference an add_to_cashflow automation in this business'
      USING ERRCODE = '42501';
  END IF;

  NEW.source_event_key := btrim(NEW.source_event_key);
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.validate_cashflow_automation_source() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS cashflow_automation_source_guard ON public.cashflow_entries;
CREATE TRIGGER cashflow_automation_source_guard
  BEFORE INSERT OR UPDATE OF business_id, source_automation_id, source_event_key
  ON public.cashflow_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_cashflow_automation_source();

-- Deal and task event keys remain stable when the same pg_net request is
-- delivered more than once, but change when the source row changes again.
CREATE OR REPLACE FUNCTION public.trigger_deal_automation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, extensions, net, pg_temp
AS $function$
DECLARE
  v_trigger_types text[] := ARRAY[]::text[];
  v_trigger_type text;
  v_webhook_url text;
  v_secret text;
  v_event_key text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_trigger_types := array_append(v_trigger_types, 'deal_created');
  ELSIF NEW.stage IS DISTINCT FROM OLD.stage THEN
    v_trigger_types := array_append(v_trigger_types, 'deal_stage_changed');
    IF NEW.stage = 'won' AND OLD.stage IS DISTINCT FROM 'won' THEN
      v_trigger_types := array_append(v_trigger_types, 'deal_won');
    ELSIF NEW.stage = 'lost' AND OLD.stage IS DISTINCT FROM 'lost' THEN
      v_trigger_types := array_append(v_trigger_types, 'deal_lost');
    END IF;
  END IF;

  IF cardinality(v_trigger_types) = 0 THEN
    RETURN NEW;
  END IF;

  v_webhook_url := current_setting('app.settings.automation_webhook_url', true);
  v_secret := COALESCE(current_setting('app.settings.automation_secret', true), '');
  IF v_webhook_url IS NULL OR v_webhook_url = '' OR v_secret = '' THEN
    RETURN NEW;
  END IF;

  FOREACH v_trigger_type IN ARRAY v_trigger_types LOOP
    v_event_key := 'deal:' || NEW.id::text || ':' ||
      COALESCE(to_jsonb(NEW)->>'updated_at', to_jsonb(NEW)->>'created_at', 'unknown')
      || ':' || v_trigger_type;

    PERFORM net.http_post(
      url := v_webhook_url || '/functions/v1/execute-automation',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'X-Automation-Secret', v_secret
      ),
      body := jsonb_build_object(
        'trigger', v_trigger_type,
        'payload', jsonb_build_object(
          'deal_id', NEW.id,
          'title', NEW.title,
          'deal_title', NEW.title,
          'stage', NEW.stage,
          'from_stage', CASE WHEN TG_OP = 'UPDATE' THEN OLD.stage ELSE NULL END,
          'to_stage', NEW.stage,
          'value', NEW.value,
          'contact_id', NEW.contact_id,
          'event_key', v_event_key
        )
      )
    );
  END LOOP;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Deal automation trigger failed: %', SQLERRM;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.trigger_task_automation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, extensions, net, pg_temp
AS $function$
DECLARE
  v_trigger_types text[] := ARRAY[]::text[];
  v_trigger_type text;
  v_webhook_url text;
  v_secret text;
  v_event_key text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_trigger_types := array_append(v_trigger_types, 'task_created');
  ELSIF NEW.status = 'done' AND OLD.status IS DISTINCT FROM 'done' THEN
    v_trigger_types := array_append(v_trigger_types, 'task_completed');
  END IF;

  IF NEW.status IS DISTINCT FROM 'done'
     AND NEW.due_date IS NOT NULL
     AND NEW.due_date <= NOW() + INTERVAL '24 hours'
     AND NEW.due_date > NOW()
     AND (TG_OP = 'INSERT' OR NEW.due_date IS DISTINCT FROM OLD.due_date) THEN
    v_trigger_types := array_append(v_trigger_types, 'task_due_soon');
  END IF;

  IF cardinality(v_trigger_types) = 0 THEN
    RETURN NEW;
  END IF;

  v_webhook_url := current_setting('app.settings.automation_webhook_url', true);
  v_secret := COALESCE(current_setting('app.settings.automation_secret', true), '');
  IF v_webhook_url IS NULL OR v_webhook_url = '' OR v_secret = '' THEN
    RETURN NEW;
  END IF;

  FOREACH v_trigger_type IN ARRAY v_trigger_types LOOP
    v_event_key := 'task:' || NEW.id::text || ':' ||
      COALESCE(to_jsonb(NEW)->>'updated_at', to_jsonb(NEW)->>'created_at', 'unknown')
      || ':' || v_trigger_type;

    PERFORM net.http_post(
      url := v_webhook_url || '/functions/v1/execute-automation',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'X-Automation-Secret', v_secret
      ),
      body := jsonb_build_object(
        'trigger', v_trigger_type,
        'payload', jsonb_build_object(
          'task_id', NEW.id,
          'title', NEW.title,
          'status', NEW.status,
          'due_date', NEW.due_date,
          'event_key', v_event_key
        )
      )
    );
  END LOOP;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Task automation trigger failed: %', SQLERRM;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.trigger_invoice_automation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, extensions, net, pg_temp
AS $invoice$
DECLARE
  v_trigger_type text;
  v_webhook_url text;
  v_secret text;
  v_event_key text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_trigger_type := 'invoice_created';
  ELSIF TG_OP = 'UPDATE' AND NEW.status = 'paid' AND OLD.status IS DISTINCT FROM 'paid' THEN
    v_trigger_type := 'invoice_paid';
  ELSE
    RETURN NEW;
  END IF;

  v_webhook_url := current_setting('app.settings.automation_webhook_url', true);
  v_secret := COALESCE(current_setting('app.settings.automation_secret', true), '');
  IF v_webhook_url IS NULL OR v_webhook_url = '' OR v_secret = '' THEN
    RETURN NEW;
  END IF;
  v_event_key := 'invoice:' || NEW.id::text || ':' ||
    COALESCE(to_jsonb(NEW)->>'updated_at', to_jsonb(NEW)->>'created_at', 'unknown');

  PERFORM net.http_post(
    url := v_webhook_url || '/functions/v1/execute-automation',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'X-Automation-Secret', v_secret
    ),
    body := jsonb_build_object(
      'trigger', v_trigger_type,
      'payload', jsonb_build_object(
        'invoice_id', NEW.id,
        'client_name', NEW.client_name,
        'total', NEW.total,
        'event_key', v_event_key
      )
    )
  );
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Invoice automation trigger failed: %', SQLERRM;
  RETURN NEW;
END;
$invoice$;

CREATE OR REPLACE FUNCTION public.trigger_staff_automation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, extensions, net, pg_temp
AS $staff$
DECLARE
  v_webhook_url text;
  v_secret text;
  v_event_key text;
BEGIN
  v_webhook_url := current_setting('app.settings.automation_webhook_url', true);
  v_secret := COALESCE(current_setting('app.settings.automation_secret', true), '');
  IF v_webhook_url IS NULL OR v_webhook_url = '' OR v_secret = '' THEN
    RETURN NEW;
  END IF;
  v_event_key := 'staff:' || NEW.id::text || ':' ||
    COALESCE(to_jsonb(NEW)->>'created_at', to_jsonb(NEW)->>'updated_at', 'unknown');

  PERFORM net.http_post(
    url := v_webhook_url || '/functions/v1/execute-automation',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'X-Automation-Secret', v_secret
    ),
    body := jsonb_build_object(
      'trigger', 'staff_joined',
      'payload', jsonb_build_object(
        'staff_id', NEW.id,
        'staff_name', NEW.full_name,
        'role', NEW.role,
        'event_key', v_event_key
      )
    )
  );
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Staff automation trigger failed: %', SQLERRM;
  RETURN NEW;
END;
$staff$;

DROP TRIGGER IF EXISTS on_deal_updated_automation ON public.deals;
DROP TRIGGER IF EXISTS on_invoice_updated_automation ON public.invoices;
DROP TRIGGER IF EXISTS on_task_updated_automation ON public.tasks;
DROP TRIGGER IF EXISTS on_staff_created_automation ON public.staff;

DROP TRIGGER IF EXISTS invoice_automation_trigger ON public.invoices;
CREATE TRIGGER invoice_automation_trigger
  AFTER INSERT OR UPDATE ON public.invoices
  FOR EACH ROW EXECUTE FUNCTION public.trigger_invoice_automation();

DROP TRIGGER IF EXISTS staff_automation_trigger ON public.staff;
CREATE TRIGGER staff_automation_trigger
  AFTER INSERT ON public.staff
  FOR EACH ROW EXECUTE FUNCTION public.trigger_staff_automation();

REVOKE ALL ON FUNCTION public.trigger_deal_automation() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trigger_task_automation() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trigger_invoice_automation() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trigger_staff_automation() FROM PUBLIC, anon, authenticated;

-- Idempotent deal mutations use a transactional effect receipt. This protects
-- non-additive automation actions (notably value_change) if a worker crashes
-- after the deal update but before it marks the run successful.
CREATE TABLE IF NOT EXISTS public.automation_effects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  automation_id uuid NOT NULL,
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  effect_type text NOT NULL,
  target_id uuid NOT NULL,
  event_key text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT automation_effects_event_unique UNIQUE (automation_id, effect_type, event_key)
);

ALTER TABLE public.automation_effects ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.automation_effects FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.automation_effects TO service_role;

CREATE OR REPLACE FUNCTION public.apply_automation_deal_update(
  p_automation_id uuid,
  p_business_id uuid,
  p_deal_id uuid,
  p_event_key text,
  p_stage text DEFAULT NULL,
  p_notes text DEFAULT NULL,
  p_value_change numeric DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $deal_update$
DECLARE
  v_automation_business_id uuid;
  v_automation_action_type text;
  v_automation_enabled boolean;
  v_effect_id uuid;
BEGIN
  IF p_event_key IS NULL OR length(btrim(p_event_key)) = 0 OR length(p_event_key) > 200 THEN
    RAISE EXCEPTION 'Deal automation update requires a stable event key'
      USING ERRCODE = '22023';
  END IF;

  IF p_stage IS NULL AND p_notes IS NULL AND p_value_change IS NULL THEN
    RAISE EXCEPTION 'Deal automation update has no fields to change'
      USING ERRCODE = '22023';
  END IF;

  SELECT a.business_id, a.action_type, a.enabled
    INTO v_automation_business_id, v_automation_action_type, v_automation_enabled
  FROM public.automations a
  WHERE a.id = p_automation_id;

  IF v_automation_enabled IS DISTINCT FROM true
     OR v_automation_business_id IS NULL OR v_automation_business_id <> p_business_id
     OR v_automation_action_type IS DISTINCT FROM 'update_deal' THEN
    RAISE EXCEPTION 'Automation does not authorize this deal update in the requested business'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.automation_effects(
    automation_id, business_id, effect_type, target_id, event_key
  )
  VALUES (p_automation_id, p_business_id, 'update_deal', p_deal_id, btrim(p_event_key))
  ON CONFLICT (automation_id, effect_type, event_key) DO NOTHING
  RETURNING id INTO v_effect_id;

  IF v_effect_id IS NULL THEN
    RETURN false;
  END IF;

  UPDATE public.deals
     SET stage = COALESCE(p_stage, stage),
         notes = COALESCE(p_notes, notes),
         value = CASE
           WHEN p_value_change IS NULL THEN value
           ELSE COALESCE(value, 0) + p_value_change
         END,
         updated_at = now()
   WHERE id = p_deal_id
     AND business_id = p_business_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Deal not found in the automation business'
      USING ERRCODE = '42501';
  END IF;

  RETURN true;
END;
$deal_update$;

REVOKE ALL ON FUNCTION public.apply_automation_deal_update(uuid,uuid,uuid,text,text,text,numeric)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.apply_automation_deal_update(uuid,uuid,uuid,text,text,text,numeric)
  TO service_role;

-- The SQL executor is the canonical path for scheduled automations and retries.
-- It claims a shared idempotency key before performing side effects. Event-driven
-- deal/task/invoice/staff automations use the Edge path below; duplicate delivery
-- is deduplicated by the same automation_runs unique key.
CREATE OR REPLACE FUNCTION public.execute_automation_action(
  p_automation_id uuid,
  p_trigger_event jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $executor$
DECLARE
  v_automation public.automations%ROWTYPE;
  v_existing public.automation_runs%ROWTYPE;
  v_run_id uuid;
  v_event_key text;
  v_started_at timestamptz := clock_timestamp();
  v_duration_ms integer;
  v_retry_count integer;
  v_max_retries integer;
  v_dead_lettered boolean;
  v_next_retry_at timestamptz;
  v_target_identifier text;
  v_recipient_count integer;
  v_recipient_staff_id uuid;
  v_recipient_user_id uuid;
  v_assignee_id uuid;
  v_channel_id uuid;
  v_channel_count integer;
  v_title text;
  v_message text;
  v_related_id uuid;
  v_related_type text;
  v_status text := 'success';
  v_error text;
BEGIN
  IF COALESCE(auth.role(), session_user::text) NOT IN ('service_role', 'postgres', 'supabase_admin') THEN
    RAISE EXCEPTION 'Trusted backend role required for automation execution'
      USING ERRCODE = '42501';
  END IF;

  SELECT *
    INTO v_automation
  FROM public.automations a
  WHERE a.id = p_automation_id
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Automation not found';
  END IF;
  IF v_automation.enabled IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Automation is disabled'
      USING ERRCODE = '42501';
  END IF;

  v_event_key := NULLIF(btrim(COALESCE(
    p_trigger_event->>'event_key',
    p_trigger_event->>'idempotency_key'
  )), '');

  IF v_automation.action_type = 'add_to_cashflow' AND v_event_key IS NULL THEN
    RAISE EXCEPTION 'Cashflow automation requires a stable event key'
      USING ERRCODE = '22023';
  END IF;

  IF v_event_key IS NOT NULL THEN
    INSERT INTO public.automation_runs(
      automation_id, trigger_event, status, idempotency_key, last_attempted_at
    )
    VALUES (
      p_automation_id, COALESCE(p_trigger_event, '{}'::jsonb),
      'running', v_event_key, now()
    )
    ON CONFLICT (automation_id, idempotency_key) DO NOTHING
    RETURNING id INTO v_run_id;

    IF v_run_id IS NULL THEN
      SELECT *
        INTO v_existing
      FROM public.automation_runs ar
      WHERE ar.automation_id = p_automation_id
        AND ar.idempotency_key = v_event_key
      FOR UPDATE;

      IF v_existing.status = 'failed'
         AND NOT COALESCE(v_existing.dead_lettered, false)
         AND COALESCE(v_existing.retry_count, 0) < COALESCE(v_existing.max_retries, 3)
         AND (v_existing.next_retry_at IS NULL OR v_existing.next_retry_at <= now()) THEN
        UPDATE public.automation_runs
           SET status = 'running',
               error_message = NULL,
               next_retry_at = NULL,
               last_attempted_at = now()
         WHERE id = v_existing.id
        RETURNING id INTO v_run_id;
      ELSIF v_existing.status = 'running'
         AND (v_existing.last_attempted_at IS NULL
              OR v_existing.last_attempted_at < now() - interval '15 minutes') THEN
        UPDATE public.automation_runs
           SET last_attempted_at = now()
         WHERE id = v_existing.id
        RETURNING id INTO v_run_id;
      ELSE
        RETURN v_existing.id;
      END IF;
    END IF;
  ELSE
    INSERT INTO public.automation_runs(
      automation_id, trigger_event, status, last_attempted_at
    )
    VALUES (
      p_automation_id, COALESCE(p_trigger_event, '{}'::jsonb), 'running', now()
    )
    RETURNING id INTO v_run_id;
  END IF;

  BEGIN
    IF v_automation.action_type = 'create_task' THEN
      v_assignee_id := NULL;
      v_target_identifier := NULLIF(v_automation.action_config->>'assignee_id', '');
      IF v_target_identifier IS NOT NULL THEN
        SELECT count(*) INTO v_recipient_count
        FROM public.staff s
        WHERE s.business_id = v_automation.business_id
          AND (s.id::text = v_target_identifier OR s.user_id::text = v_target_identifier)
          AND COALESCE(s.active, true)
          AND COALESCE(s.is_active, true);
        IF v_recipient_count <> 1 THEN
          RAISE EXCEPTION 'Task assignee must resolve to one active staff member in the automation business'
            USING ERRCODE = '42501';
        END IF;
        SELECT s.id INTO v_assignee_id
        FROM public.staff s
        WHERE s.business_id = v_automation.business_id
          AND (s.id::text = v_target_identifier OR s.user_id::text = v_target_identifier)
          AND COALESCE(s.active, true)
          AND COALESCE(s.is_active, true);
      END IF;

      INSERT INTO public.tasks(
        business_id, title, description, priority, assignee_id, status
      )
      VALUES (
        v_automation.business_id,
        v_automation.action_config->>'title',
        REPLACE(
          REPLACE(v_automation.action_config->>'description',
            '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', '')),
          '{{contact_name}}', COALESCE(p_trigger_event->>'contact_name', '')
        ),
        COALESCE(v_automation.action_config->>'priority', 'medium'),
        v_assignee_id,
        'todo'
      );

    ELSIF v_automation.action_type = 'send_notification' THEN
      v_target_identifier := COALESCE(
        NULLIF(v_automation.action_config->>'user_id', ''),
        NULLIF(v_automation.action_config->>'staff_id', ''),
        NULLIF(p_trigger_event->>'user_id', ''),
        NULLIF(p_trigger_event->>'staff_id', '')
      );
      IF v_target_identifier IS NULL THEN
        RAISE EXCEPTION 'Notification automation requires a recipient in the same business'
          USING ERRCODE = '22023';
      END IF;

      SELECT count(*) INTO v_recipient_count
      FROM public.staff s
      WHERE s.business_id = v_automation.business_id
        AND (s.id::text = v_target_identifier OR s.user_id::text = v_target_identifier)
        AND COALESCE(s.active, true)
        AND COALESCE(s.is_active, true);
      IF v_recipient_count <> 1 THEN
        RAISE EXCEPTION 'Notification recipient must resolve to one active staff member in the automation business'
          USING ERRCODE = '42501';
      END IF;

      SELECT s.user_id INTO v_recipient_user_id
      FROM public.staff s
      WHERE s.business_id = v_automation.business_id
        AND (s.id::text = v_target_identifier OR s.user_id::text = v_target_identifier)
        AND COALESCE(s.active, true)
        AND COALESCE(s.is_active, true);

      IF v_recipient_user_id IS NULL THEN
        RAISE EXCEPTION 'Notification recipient has no authenticated user identity'
          USING ERRCODE = '42501';
      END IF;

      v_title := COALESCE(NULLIF(v_automation.action_config->>'title', ''), 'Automation Update');
      v_message := COALESCE(NULLIF(v_automation.action_config->>'message', ''), 'An automated update occurred.');
      v_message := REPLACE(v_message, '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', ''));
      v_message := REPLACE(v_message, '{{contact_name}}', COALESCE(p_trigger_event->>'contact_name', ''));
      v_message := REPLACE(v_message, '{{value}}', COALESCE(p_trigger_event->>'value', '0'));
      v_related_id := COALESCE(
        NULLIF(p_trigger_event->>'deal_id', ''),
        NULLIF(p_trigger_event->>'task_id', ''),
        NULLIF(p_trigger_event->>'invoice_id', '')
      )::uuid;
      v_related_type := CASE
        WHEN p_trigger_event ? 'deal_id' THEN 'deal'
        WHEN p_trigger_event ? 'task_id' THEN 'task'
        WHEN p_trigger_event ? 'invoice_id' THEN 'invoice'
        ELSE NULL
      END;

      INSERT INTO public.notifications(
        user_id, business_id, title, message, type, related_id, related_type
      )
      VALUES (
        v_recipient_user_id, v_automation.business_id, v_title, v_message,
        COALESCE(v_automation.action_config->>'type', 'automation'),
        v_related_id, v_related_type
      );

    ELSIF v_automation.action_type = 'add_to_cashflow' THEN
      INSERT INTO public.cashflow_entries(
        business_id, type, category, amount, description, date,
        reference_id, staff_id, source_automation_id, source_event_key
      )
      VALUES (
        v_automation.business_id,
        v_automation.action_config->>'type',
        COALESCE(v_automation.action_config->>'category', 'Automation'),
        (v_automation.action_config->>'amount')::decimal,
        REPLACE(
          REPLACE(v_automation.action_config->>'description',
            '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', '')),
          '{{amount}}', COALESCE(p_trigger_event->>'amount', '0')
        ),
        CURRENT_DATE,
        COALESCE(p_trigger_event->>'deal_id', p_trigger_event->>'invoice_id')::uuid,
        v_automation.created_by,
        v_automation.id,
        v_event_key
      )
      ON CONFLICT (source_automation_id, source_event_key) DO NOTHING;

    ELSIF v_automation.action_type = 'award_merit' THEN
      v_target_identifier := COALESCE(
        NULLIF(v_automation.action_config->>'staff_id', ''),
        NULLIF(v_automation.action_config->>'user_id', ''),
        NULLIF(p_trigger_event->>'staff_id', '')
      );
      SELECT count(*) INTO v_recipient_count
      FROM public.staff s
      WHERE s.business_id = v_automation.business_id
        AND (s.id::text = v_target_identifier OR s.user_id::text = v_target_identifier)
        AND COALESCE(s.active, true)
        AND COALESCE(s.is_active, true);
      IF v_recipient_count <> 1 THEN
        RAISE EXCEPTION 'Merit recipient must resolve to one active staff member in the automation business'
          USING ERRCODE = '42501';
      END IF;
      SELECT s.id INTO v_recipient_staff_id
      FROM public.staff s
      WHERE s.business_id = v_automation.business_id
        AND (s.id::text = v_target_identifier OR s.user_id::text = v_target_identifier)
        AND COALESCE(s.active, true)
        AND COALESCE(s.is_active, true);

      INSERT INTO public.merit_entries(business_id, staff_id, points, reason, awarded_by)
      VALUES (
        v_automation.business_id,
        v_recipient_staff_id,
        COALESCE(NULLIF(v_automation.action_config->>'points', '')::int, 10),
        REPLACE(v_automation.action_config->>'reason', '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', '')),
        v_automation.created_by
      );

    ELSIF v_automation.action_type = 'post_to_chat' THEN
      v_channel_id := NULLIF(v_automation.action_config->>'channel_id', '')::uuid;
      SELECT count(*) INTO v_channel_count
      FROM public.channels c
      JOIN public.channel_members cm ON cm.channel_id = c.id
      WHERE c.id = v_channel_id
        AND c.business_id = v_automation.business_id
        AND cm.staff_id = v_automation.created_by;
      IF v_channel_count <> 1 THEN
        RAISE EXCEPTION 'Automation creator must belong to a chat channel in the automation business'
          USING ERRCODE = '42501';
      END IF;

      INSERT INTO public.messages(channel_id, sender_id, content, message_type)
      VALUES (
        v_channel_id,
        v_automation.created_by,
        REPLACE(
          REPLACE(v_automation.action_config->>'message',
            '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', '')),
          '{{value}}', COALESCE(p_trigger_event->>'value', '0')
        ),
        'text'
      );
    ELSIF v_automation.action_type = 'update_deal' THEN
      v_target_identifier := COALESCE(
        NULLIF(v_automation.action_config->>'deal_id', ''),
        NULLIF(p_trigger_event->>'deal_id', '')
      );
      IF v_target_identifier IS NULL THEN
        RAISE EXCEPTION 'Update deal automation requires a deal ID'
          USING ERRCODE = '22023';
      END IF;

      PERFORM public.apply_automation_deal_update(
        v_automation.id,
        v_automation.business_id,
        v_target_identifier::uuid,
        v_event_key,
        NULLIF(v_automation.action_config->>'stage', ''),
        CASE
          WHEN v_automation.action_config ? 'notes'
          THEN REPLACE(v_automation.action_config->>'notes', '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', ''))
          ELSE NULL
        END,
        NULLIF(v_automation.action_config->>'value_change', '')::numeric
      );

    ELSE
      v_status := 'skipped';
      v_error := 'Unknown action type: ' || COALESCE(v_automation.action_type, 'NULL');
    END IF;

    v_duration_ms := GREATEST(0, (extract(epoch FROM (clock_timestamp() - v_started_at)) * 1000)::integer);

    IF v_status = 'success' THEN
      UPDATE public.automations
         SET run_count = COALESCE(run_count, 0) + 1,
             last_run_at = now(),
             last_run_status = 'success'
       WHERE id = p_automation_id;
    END IF;

    UPDATE public.automation_runs
       SET status = v_status,
           error_message = v_error,
           duration_ms = v_duration_ms,
           executed_at = now(),
           last_attempted_at = now(),
           next_retry_at = NULL
     WHERE id = v_run_id;

  EXCEPTION WHEN OTHERS THEN
    v_error := SQLERRM;
    v_duration_ms := GREATEST(0, (extract(epoch FROM (clock_timestamp() - v_started_at)) * 1000)::integer);

    SELECT COALESCE(retry_count, 0), COALESCE(max_retries, 3)
      INTO v_retry_count, v_max_retries
    FROM public.automation_runs
    WHERE id = v_run_id;

    v_retry_count := COALESCE(v_retry_count, 0) + 1;
    v_dead_lettered := v_retry_count >= COALESCE(v_max_retries, 3);
    v_next_retry_at := CASE
      WHEN v_dead_lettered THEN NULL
      WHEN v_retry_count = 1 THEN now() + interval '30 seconds'
      WHEN v_retry_count = 2 THEN now() + interval '2 minutes'
      ELSE now() + interval '8 minutes'
    END;

    UPDATE public.automation_runs
       SET status = 'failed',
           error_message = v_error,
           retry_count = v_retry_count,
           dead_lettered = v_dead_lettered,
           next_retry_at = v_next_retry_at,
           last_attempted_at = now(),
           duration_ms = v_duration_ms
     WHERE id = v_run_id;

    UPDATE public.automations
       SET last_run_at = now(),
           last_run_status = 'failed'
     WHERE id = p_automation_id;

    INSERT INTO public.automation_logs(automation_id, run_id, level, message)
    VALUES (p_automation_id, v_run_id, 'error', v_error);
  END;

  RETURN v_run_id;
END;
$executor$;

-- Scheduled execution remains on the canonical SQL path. Keep hourly
-- rescheduling and add a stable key based on the scheduled occurrence.
-- Move legacy hourly "scheduled" rows onto the next_run_at queue before
-- retiring the older run_due_automations cron. Preserve the old hourly
-- cadence using trigger_config.last_run_at when it exists.
UPDATE public.automations
   SET next_run_at = COALESCE(
     NULLIF(trigger_config->>'last_run_at', '')::timestamptz + interval '1 hour',
     now()
   )
 WHERE trigger_type = 'scheduled'
   AND enabled = true
   AND next_run_at IS NULL
   AND NULLIF(trigger_config->>'cron', '') IS NOT NULL;

-- Restore the documented owner-only contract for the automation health RPC.
-- The original guard accepted any staff member despite the owner-gated comment.
-- This replacement also pins search_path for SECURITY DEFINER execution.
CREATE OR REPLACE FUNCTION public.automation_health(p_business_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $automation_health$
DECLARE
  v_out jsonb;
BEGIN
  IF p_business_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.get_current_staff() cs
    WHERE cs.business_id = p_business_id
      AND cs.role = 'owner'
  ) THEN
    RETURN jsonb_build_object('authorized', false);
  END IF;

  SELECT jsonb_build_object(
    'authorized', true,
    'total_automations',
      (SELECT count(*) FROM public.automations a WHERE a.business_id = p_business_id),
    'enabled_automations',
      (SELECT count(*) FROM public.automations a WHERE a.business_id = p_business_id AND a.enabled),
    'total_runs',
      (SELECT count(*) FROM public.automation_runs ar
       JOIN public.automations a ON a.id = ar.automation_id
       WHERE a.business_id = p_business_id),
    'successful_runs',
      (SELECT count(*) FROM public.automation_runs ar
       JOIN public.automations a ON a.id = ar.automation_id
       WHERE a.business_id = p_business_id AND ar.status = 'success'),
    'failed_runs',
      (SELECT count(*) FROM public.automation_runs ar
       JOIN public.automations a ON a.id = ar.automation_id
       WHERE a.business_id = p_business_id AND ar.status = 'failed'),
    'never_run',
      (SELECT jsonb_agg(jsonb_build_object(
        'id', a.id, 'name', a.name,
        'trigger_type', a.trigger_type, 'action_type', a.action_type,
        'enabled', a.enabled, 'created_at', a.created_at
      ) ORDER BY a.created_at DESC)
       FROM public.automations a
       WHERE a.business_id = p_business_id
         AND NOT EXISTS (
           SELECT 1 FROM public.automation_runs ar WHERE ar.automation_id = a.id
         )),
    'recent_runs', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', recent.id, 'automation_name', recent.automation_name,
        'trigger_type', recent.trigger_type, 'status', recent.status,
        'error_message', recent.error_message, 'executed_at', recent.executed_at
      ) ORDER BY recent.executed_at DESC)
      FROM (
        SELECT ar.id, a.name AS automation_name, a.trigger_type,
               ar.status, ar.error_message, ar.executed_at
        FROM public.automation_runs ar
        JOIN public.automations a ON a.id = ar.automation_id
        WHERE a.business_id = p_business_id
        ORDER BY ar.executed_at DESC
        LIMIT 20
      ) recent
    ), '[]'::jsonb)
  ) INTO v_out;

  RETURN v_out;
END;
$automation_health$;

REVOKE ALL ON FUNCTION public.automation_health(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.automation_health(uuid) TO authenticated;

-- The DLQ health endpoint is also documented as owner-gated. The historical
-- implementation checked membership only and had no fixed search_path.
CREATE OR REPLACE FUNCTION public.automation_health_with_dlq(p_business_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $automation_health_dlq$
DECLARE
  v_summary jsonb;
  v_dead_lettered jsonb;
BEGIN
  IF p_business_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.get_current_staff() cs
    WHERE cs.business_id = p_business_id
      AND cs.role = 'owner'
  ) THEN
    RETURN jsonb_build_object('authorized', false);
  END IF;

  SELECT jsonb_build_object(
    'total_failed', count(*) FILTER (WHERE ar.status = 'failed'),
    'total_retried', count(*) FILTER (WHERE ar.retry_count > 0 AND ar.status = 'success'),
    'dead_lettered_count', count(*) FILTER (WHERE ar.dead_lettered = true),
    'avg_retries_to_success',
      COALESCE(ROUND(AVG(ar.retry_count) FILTER (WHERE ar.status = 'success' AND ar.retry_count > 0), 1), 0)
  ) INTO v_summary
  FROM public.automation_runs ar
  JOIN public.automations a ON a.id = ar.automation_id
  WHERE a.business_id = p_business_id;

  SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.executed_at DESC), '[]'::jsonb)
    INTO v_dead_lettered
  FROM (
    SELECT ar.id, a.name AS automation_name, ar.error_message, ar.retry_count,
           ar.executed_at, ar.last_attempted_at
    FROM public.automation_runs ar
    JOIN public.automations a ON a.id = ar.automation_id
    WHERE a.business_id = p_business_id
      AND ar.dead_lettered = true
    ORDER BY ar.executed_at DESC
    LIMIT 20
  ) t;

  RETURN jsonb_build_object(
    'authorized', true,
    'summary', v_summary,
    'dead_lettered', v_dead_lettered
  );
END;
$automation_health_dlq$;

REVOKE ALL ON FUNCTION public.automation_health_with_dlq(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.automation_health_with_dlq(uuid) TO authenticated;

-- Revival is a privileged owner operation. Derive the tenant from the run,
-- lock only a genuinely dead-lettered run, and never let a member revive it.
CREATE OR REPLACE FUNCTION public.revive_dead_lettered_automation(p_run_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $revive_dead_lettered$
DECLARE
  v_business_id uuid;
  v_automation_enabled boolean;
  v_updated integer;
BEGIN
  SELECT a.business_id, a.enabled
    INTO v_business_id, v_automation_enabled
  FROM public.automation_runs ar
  JOIN public.automations a ON a.id = ar.automation_id
  WHERE ar.id = p_run_id
    AND ar.dead_lettered = true
  FOR UPDATE OF ar;

  IF NOT FOUND OR v_automation_enabled IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Enabled dead-lettered automation run not found'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.get_current_staff() cs
    WHERE cs.business_id = v_business_id
      AND cs.role = 'owner'
  ) THEN
    RAISE EXCEPTION 'Only a business owner may revive a dead-lettered automation'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.automation_runs
     SET dead_lettered = false,
         retry_count = 0,
         next_retry_at = now(),
         error_message = NULL
   WHERE id = p_run_id
     AND dead_lettered = true;
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'Dead-lettered automation run changed during revival'
      USING ERRCODE = '40001';
  END IF;
END;
$revive_dead_lettered$;

REVOKE ALL ON FUNCTION public.revive_dead_lettered_automation(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.revive_dead_lettered_automation(uuid) TO authenticated;

-- run_due_automations() was created SECURITY DEFINER in the legacy scheduler
-- migration without revoking PostgreSQL's default PUBLIC EXECUTE grant. Retire
-- the callable entry point as well as its cron job; the function owner can still
-- execute it if operational recovery explicitly requires it.
REVOKE ALL ON FUNCTION public.run_due_automations()
  FROM PUBLIC, anon, authenticated, service_role;

-- 051 owns the canonical minute-level job calling execute_due_automations().
-- Retire the older hourly job so the same scheduled automation cannot execute
-- through both run_due_automations() and the idempotent queue.
DO $retire_legacy_scheduler$
BEGIN
  BEGIN
    PERFORM cron.unschedule('avenize-scheduled-automations');
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;
  BEGIN
    PERFORM extensions.cron.unschedule('avenize-scheduled-automations');
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;
END
$retire_legacy_scheduler$;

CREATE OR REPLACE FUNCTION public.execute_due_automations()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, storage, pg_temp
AS $scheduler$
DECLARE
  due record;
BEGIN
  IF COALESCE(auth.role(), session_user::text) NOT IN ('service_role', 'postgres', 'supabase_admin') THEN
    RAISE EXCEPTION 'Trusted backend role required for automation execution'
      USING ERRCODE = '42501';
  END IF;

  FOR due IN
    SELECT id, business_id, trigger_type, trigger_config, next_run_at
    FROM public.automations
    WHERE trigger_type IN ('schedule', 'scheduled')
      AND enabled = true
      AND next_run_at IS NOT NULL
      AND next_run_at <= now()
    ORDER BY next_run_at
    LIMIT 50
    FOR UPDATE SKIP LOCKED
  LOOP
    BEGIN
      PERFORM public.execute_automation_action(
        due.id,
        jsonb_build_object(
          'trigger_type', due.trigger_type,
          'scheduled_at', due.next_run_at,
          'business_id', due.business_id,
          'event_key', 'schedule:' || due.id::text || ':' || due.next_run_at::text
        )
      );
      UPDATE public.automations
         SET next_run_at = date_trunc('hour', now()) + interval '1 hour',
             updated_at = now()
       WHERE id = due.id
         AND business_id = due.business_id
         AND next_run_at = due.next_run_at;
    EXCEPTION WHEN OTHERS THEN
      UPDATE public.automations
         SET last_run_at = now(),
             last_run_status = 'failed',
             updated_at = now()
       WHERE id = due.id
         AND business_id = due.business_id;
    END;
  END LOOP;
END;
$scheduler$;

-- The retry sweeper reuses the same run ID/idempotency key. It no longer
-- marks a failed execution successful merely because the function returned.
CREATE OR REPLACE FUNCTION public.reprocess_failed_automations()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $retry$
DECLARE
  v_run public.automation_runs%ROWTYPE;
  v_automation public.automations%ROWTYPE;
  v_event jsonb;
  v_key text;
  v_result_id uuid;
  v_status text;
  v_count integer := 0;
BEGIN
  IF COALESCE(auth.role(), session_user::text) NOT IN ('service_role', 'postgres', 'supabase_admin') THEN
    RAISE EXCEPTION 'Trusted backend role required for automation execution'
      USING ERRCODE = '42501';
  END IF;

  FOR v_run IN
    SELECT *
    FROM public.automation_runs
    WHERE status = 'failed'
      AND COALESCE(dead_lettered, false) = false
      AND (next_retry_at IS NULL OR next_retry_at <= now())
    ORDER BY next_retry_at
    LIMIT 50
    FOR UPDATE SKIP LOCKED
  LOOP
    SELECT * INTO v_automation
    FROM public.automations
    WHERE id = v_run.automation_id;

    IF NOT FOUND OR NOT v_automation.enabled THEN
      UPDATE public.automation_runs
         SET dead_lettered = true, next_retry_at = NULL
       WHERE id = v_run.id;
      CONTINUE;
    END IF;

    v_key := COALESCE(v_run.idempotency_key, 'legacy-run:' || v_run.id::text);
    v_event := COALESCE(v_run.trigger_event, '{}'::jsonb)
      || jsonb_build_object('event_key', v_key);

    IF v_run.idempotency_key IS NULL THEN
      UPDATE public.automation_runs
         SET idempotency_key = v_key, trigger_event = v_event
       WHERE id = v_run.id;
    END IF;

    v_result_id := public.execute_automation_action(v_automation.id, v_event);
    SELECT status INTO v_status
    FROM public.automation_runs
    WHERE id = v_result_id;

    IF v_status = 'success' THEN
      v_count := v_count + 1;
    END IF;
  END LOOP;

  RETURN v_count;
END;
$retry$;

-- These legacy run-management RPCs are backend-only. The previous
-- authenticated grants allowed any signed-in user to alter another run.
CREATE OR REPLACE FUNCTION public.mark_automation_run_failed(p_run_id uuid, p_error text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $mark_failed$
DECLARE
  v_run public.automation_runs%ROWTYPE;
  v_retry_count integer;
  v_max_retries integer;
  v_delay_seconds integer;
BEGIN
  IF COALESCE(auth.role(), session_user::text) NOT IN ('service_role', 'postgres', 'supabase_admin') THEN
    RAISE EXCEPTION 'Trusted backend role required'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_run
  FROM public.automation_runs
  WHERE id = p_run_id
  FOR UPDATE;
  IF NOT FOUND THEN RETURN; END IF;

  v_retry_count := COALESCE(v_run.retry_count, 0) + 1;
  v_max_retries := COALESCE(v_run.max_retries, 3);
  v_delay_seconds := CASE v_retry_count
    WHEN 1 THEN 30
    WHEN 2 THEN 120
    ELSE 480
  END;

  UPDATE public.automation_runs
     SET status = 'failed',
         error_message = LEFT(COALESCE(p_error, 'unknown error'), 500),
         last_attempted_at = now(),
         retry_count = v_retry_count,
         next_retry_at = CASE
           WHEN v_retry_count < v_max_retries THEN now() + make_interval(secs => v_delay_seconds)
           ELSE NULL
         END,
         dead_lettered = v_retry_count >= v_max_retries
   WHERE id = p_run_id;
END;
$mark_failed$;

CREATE OR REPLACE FUNCTION public.mark_automation_run_success(p_run_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $mark_success$
BEGIN
  IF COALESCE(auth.role(), session_user::text) NOT IN ('service_role', 'postgres', 'supabase_admin') THEN
    RAISE EXCEPTION 'Trusted backend role required'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.automation_runs
     SET status = 'success',
         error_message = NULL,
         last_attempted_at = now(),
         next_retry_at = NULL,
         dead_lettered = false
   WHERE id = p_run_id;
END;
$mark_success$;

CREATE OR REPLACE FUNCTION public.increment_automation_stats(auto_id uuid, run_duration integer)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $stats$
BEGIN
  IF COALESCE(auth.role(), session_user::text) NOT IN ('service_role', 'postgres', 'supabase_admin') THEN
    RAISE EXCEPTION 'Trusted backend role required'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.automations
     SET run_count = COALESCE(run_count, 0) + 1,
         last_run_at = now(),
         last_run_status = 'success'
   WHERE id = auto_id;
END;
$stats$;

REVOKE ALL ON FUNCTION public.mark_automation_run_failed(uuid,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mark_automation_run_failed(uuid,text) TO service_role;
REVOKE ALL ON FUNCTION public.mark_automation_run_success(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mark_automation_run_success(uuid) TO service_role;
REVOKE ALL ON FUNCTION public.increment_automation_stats(uuid,integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.increment_automation_stats(uuid,integer) TO service_role;

REVOKE ALL ON FUNCTION public.execute_automation_action(uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.execute_automation_action(uuid,jsonb) TO service_role;
REVOKE ALL ON FUNCTION public.execute_due_automations() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.execute_due_automations() TO service_role;
REVOKE ALL ON FUNCTION public.reprocess_failed_automations() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reprocess_failed_automations() TO service_role;

DO $verify$
DECLARE
  v_executor text;
  v_scheduler text;
  v_cashflow_guard text;
  v_deal_update text;
  v_legacy_job_count integer;
  v_canonical_job_count integer;
  v_cron_job_table regclass;
  v_legacy_executor_callable boolean;
  v_automation_health text;
  v_automation_health_dlq text;
  v_revive_dead_lettered text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public'
      AND indexname = 'cashflow_entries_automation_event_uidx'
  ) THEN
    RAISE EXCEPTION 'Cashflow automation idempotency index is missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'cashflow_entries'
      AND column_name = 'source_event_key'
  ) THEN
    RAISE EXCEPTION 'Cashflow source event key column is missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public'
      AND indexname = 'automation_runs_automation_idempotency_uidx'
  ) THEN
    RAISE EXCEPTION 'Automation run idempotency index is missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.automation_runs'::regclass
      AND conname = 'automation_runs_status_check'
      AND position('running' IN pg_get_constraintdef(oid)) > 0
  ) THEN
    RAISE EXCEPTION 'Automation runs must support the running claim state';
  END IF;

  v_executor := pg_get_functiondef('public.execute_automation_action(uuid,jsonb)'::regprocedure);
  v_scheduler := pg_get_functiondef('public.execute_due_automations()'::regprocedure);
  v_cashflow_guard := pg_get_functiondef('public.validate_cashflow_automation_source()'::regprocedure);
  v_deal_update := pg_get_functiondef('public.apply_automation_deal_update(uuid,uuid,uuid,text,text,text,numeric)'::regprocedure);
  IF EXISTS (
    SELECT 1
    FROM public.automations
    WHERE trigger_type = 'scheduled'
      AND enabled = true
      AND next_run_at IS NULL
      AND NULLIF(trigger_config->>'cron', '') IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Enabled legacy scheduled automations were not migrated to next_run_at';
  END IF;

  v_cron_job_table := to_regclass('cron.job');
  IF v_cron_job_table IS NOT NULL THEN
    EXECUTE 'SELECT count(*) FROM cron.job WHERE jobname = $1'
      INTO v_legacy_job_count
      USING 'avenize-scheduled-automations';
    EXECUTE 'SELECT count(*) FROM cron.job WHERE jobname = $1'
      INTO v_canonical_job_count
      USING 'avenize-due-automations';
    IF v_legacy_job_count > 0 THEN
      RAISE EXCEPTION 'Legacy duplicate automation scheduler remains installed';
    END IF;
    IF v_canonical_job_count = 0 THEN
      RAISE EXCEPTION 'Canonical avenize-due-automations scheduler is missing';
    END IF;
  END IF;

  v_automation_health := pg_get_functiondef('public.automation_health(uuid)'::regprocedure);
  IF position('SET search_path' IN v_automation_health) = 0
     OR position('cs.role = ''owner''' IN v_automation_health) = 0
     OR position('LIMIT 20' IN v_automation_health) = 0
     OR has_function_privilege('anon', 'public.automation_health(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.automation_health(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'automation_health must be search-path pinned, owner-only, and authenticated-callable only';
  END IF;

  v_automation_health_dlq := pg_get_functiondef('public.automation_health_with_dlq(uuid)'::regprocedure);
  v_revive_dead_lettered := pg_get_functiondef('public.revive_dead_lettered_automation(uuid)'::regprocedure);
  IF position('SET search_path' IN v_automation_health_dlq) = 0
     OR position('cs.role = ''owner''' IN v_automation_health_dlq) = 0
     OR position('SET search_path' IN v_revive_dead_lettered) = 0
     OR position('cs.role = ''owner''' IN v_revive_dead_lettered) = 0
     OR position('ar.dead_lettered = true' IN v_revive_dead_lettered) = 0
     OR has_function_privilege('anon', 'public.automation_health_with_dlq(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.revive_dead_lettered_automation(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.automation_health_with_dlq(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.revive_dead_lettered_automation(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'DLQ health/revival functions must be owner-gated and search-path pinned';
  END IF;

  v_legacy_executor_callable :=
    has_function_privilege('anon', 'public.run_due_automations()', 'EXECUTE')
    OR has_function_privilege('authenticated', 'public.run_due_automations()', 'EXECUTE')
    OR has_function_privilege('service_role', 'public.run_due_automations()', 'EXECUTE');
  IF v_legacy_executor_callable THEN
    RAISE EXCEPTION 'Legacy SECURITY DEFINER scheduler remains executable by API roles';
  END IF;

  IF position('v_automation.enabled' IN v_executor) = 0
     OR position('v_automation_enabled' IN v_deal_update) = 0
     OR position('add_to_cashflow' IN v_cashflow_guard) = 0
     OR position('idempotency_key' IN v_executor) = 0
     OR position('source_event_key' IN v_executor) = 0
     OR position('notifications' IN v_executor) = 0
     OR position('channel_members' IN v_executor) = 0
     OR position('apply_automation_deal_update' IN v_executor) = 0
     OR NOT has_function_privilege('service_role',
       'public.apply_automation_deal_update(uuid,uuid,uuid,text,text,text,numeric)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.apply_automation_deal_update(uuid,uuid,uuid,text,text,text,numeric)', 'EXECUTE')
     OR position('schedule:' IN v_scheduler) = 0
     OR position('date_trunc' IN v_scheduler) = 0 THEN
    RAISE EXCEPTION 'Canonical SQL automation executor or recurring scheduler lost idempotency, tenant validation or recurrence contract';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE NOT tgisinternal
      AND (
        (tgrelid = 'public.deals'::regclass AND tgname = 'on_deal_updated_automation')
        OR (tgrelid = 'public.invoices'::regclass AND tgname = 'on_invoice_updated_automation')
        OR (tgrelid = 'public.tasks'::regclass AND tgname = 'on_task_updated_automation')
        OR (tgrelid = 'public.staff'::regclass AND tgname = 'on_staff_created_automation')
      )
  ) THEN
    RAISE EXCEPTION 'Legacy SQL event triggers remain active beside the Edge event path';
  END IF;

  IF has_function_privilege('authenticated',
       'public.execute_automation_action(uuid,jsonb)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.execute_automation_action(uuid,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege('service_role',
       'public.execute_automation_action(uuid,jsonb)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.execute_due_automations()', 'EXECUTE')
     OR NOT has_function_privilege('service_role',
       'public.execute_due_automations()', 'EXECUTE') THEN
    RAISE EXCEPTION 'Internal SQL automation executor grants are not restricted to trusted backend roles';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.deals'::regclass
      AND tgname = 'deal_automation_trigger'
      AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.tasks'::regclass
      AND tgname = 'task_automation_trigger'
      AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.invoices'::regclass
      AND tgname = 'invoice_automation_trigger'
      AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.staff'::regclass
      AND tgname = 'staff_automation_trigger'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Deal/task/invoice/staff Edge automation event triggers are incomplete';
  END IF;

  IF position('event_key' IN pg_get_functiondef('public.trigger_deal_automation()'::regprocedure)) = 0
     OR position('event_key' IN pg_get_functiondef('public.trigger_task_automation()'::regprocedure)) = 0
     OR position('search_path' IN pg_get_functiondef('public.trigger_invoice_automation()'::regprocedure)) = 0
     OR position('search_path' IN pg_get_functiondef('public.trigger_staff_automation()'::regprocedure)) = 0
     OR position('SECURITY DEFINER' IN pg_get_functiondef('public.trigger_invoice_automation()'::regprocedure)) > 0
     OR position('SECURITY DEFINER' IN pg_get_functiondef('public.trigger_staff_automation()'::regprocedure)) > 0 THEN
    RAISE EXCEPTION 'Edge event triggers must emit stable keys and run with the hardened definer context';
  END IF;

  IF has_function_privilege('authenticated',
       'public.reprocess_failed_automations()', 'EXECUTE')
     OR NOT has_function_privilege('service_role',
       'public.reprocess_failed_automations()', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.mark_automation_run_failed(uuid,text)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.mark_automation_run_success(uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.increment_automation_stats(uuid,integer)', 'EXECUTE')
     OR NOT has_function_privilege('service_role',
       'public.mark_automation_run_failed(uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role',
       'public.mark_automation_run_success(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('service_role',
       'public.increment_automation_stats(uuid,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Automation run-management RPC grants are not restricted to trusted backend roles';
  END IF;
END
$verify$;
