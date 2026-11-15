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
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $function$
DECLARE
  v_automation_business_id uuid;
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

  SELECT a.business_id
    INTO v_automation_business_id
  FROM public.automations a
  WHERE a.id = NEW.source_automation_id;

  IF v_automation_business_id IS NULL
     OR v_automation_business_id <> NEW.business_id THEN
    RAISE EXCEPTION 'Cashflow automation source does not belong to this business'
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
AS $function$
DECLARE
  v_trigger_type text;
  v_webhook_url text;
  v_secret text;
  v_event_key text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_trigger_type := 'deal_created';
  ELSIF TG_OP = 'UPDATE' THEN
    IF NEW.stage = 'won' AND OLD.stage <> 'won' THEN
      v_trigger_type := 'deal_won';
    ELSIF NEW.stage = 'lost' AND OLD.stage <> 'lost' THEN
      v_trigger_type := 'deal_lost';
    ELSIF NEW.stage <> OLD.stage THEN
      v_trigger_type := 'deal_stage_changed';
    ELSE
      RETURN NEW;
    END IF;
  END IF;

  v_webhook_url := current_setting('app.settings.automation_webhook_url', true);
  v_secret := COALESCE(current_setting('app.settings.automation_secret', true), '');
  v_event_key := 'deal:' || NEW.id::text || ':' ||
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
        'deal_id', NEW.id,
        'title', NEW.title,
        'stage', NEW.stage,
        'value', NEW.value,
        'event_key', v_event_key
      )
    )
  );

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Deal automation trigger failed: %', SQLERRM;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.trigger_task_automation()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
DECLARE
  v_trigger_type text;
  v_webhook_url text;
  v_secret text;
  v_event_key text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_trigger_type := 'task_created';
  ELSIF TG_OP = 'UPDATE' THEN
    IF NEW.status = 'done' AND OLD.status <> 'done' THEN
      v_trigger_type := 'task_completed';
    ELSE
      RETURN NEW;
    END IF;
  END IF;

  IF NEW.due_date IS NOT NULL
     AND NEW.due_date <= NOW() + INTERVAL '24 hours'
     AND NEW.due_date > NOW() THEN
    v_trigger_type := 'task_due_soon';
  END IF;

  IF v_trigger_type IS NOT NULL THEN
    v_webhook_url := current_setting('app.settings.automation_webhook_url', true);
    v_secret := COALESCE(current_setting('app.settings.automation_secret', true), '');
    v_event_key := 'task:' || NEW.id::text || ':' ||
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
          'task_id', NEW.id,
          'title', NEW.title,
          'status', NEW.status,
          'due_date', NEW.due_date,
          'event_key', v_event_key
        )
      )
    );
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Task automation trigger failed: %', SQLERRM;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.execute_due_automations()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, net, pg_temp
AS $function$
DECLARE
  due record;
  edge_url text;
  v_secret text;
BEGIN
  edge_url := current_setting('app.avenize_edge_url', true);
  IF edge_url IS NULL OR edge_url = '' THEN
    edge_url := 'https://avnenzpwqcnqvxwvtsqb.supabase.co/functions/v1/execute-automation';
  END IF;

  v_secret := COALESCE(current_setting('app.settings.automation_secret', true), '');

  FOR due IN
    SELECT id, business_id, next_run_at
    FROM public.automations
    WHERE trigger_type = 'schedule'
      AND enabled = TRUE
      AND next_run_at IS NOT NULL
      AND next_run_at <= NOW()
    ORDER BY next_run_at
    LIMIT 50
  LOOP
    PERFORM net.http_post(
      url := edge_url,
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'X-Automation-Secret', v_secret
      ),
      body := jsonb_build_object(
        'automation_id', due.id,
        'business_id', due.business_id,
        'idempotency_key', 'schedule:' || due.id::text || ':' || due.next_run_at::text
      )
    );

    UPDATE public.automations
       SET next_run_at = NULL
     WHERE id = due.id
       AND business_id = due.business_id
       AND next_run_at = due.next_run_at;
  END LOOP;
END;
$function$;

DO $verify$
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
END
$verify$;
