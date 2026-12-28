-- Avenize business digest delivery pipeline.
-- Explicit cadence opt-in, canonical email queue, truthful delivery states.
BEGIN;

-- Scheduled digests execute under service_role and use the canonical queue.
GRANT EXECUTE ON FUNCTION public.queue_email(UUID, TEXT, TEXT, JSONB, UUID) TO service_role;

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

-- Legacy rows were marked sent without a linked provider event. Their outcome
-- cannot be reconstructed, so explicitly preserve them as unverified.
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
  '<h1>{{digest_label}}</h1><p>{{business_name_html}}</p><div>{{digest_summary_html}}</div><p><a href="{{app_url}}">Open your Avenize workspace</a></p>',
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

CREATE OR REPLACE FUNCTION public.compose_business_digest_internal(
  p_business_id UUID,
  p_digest_type TEXT DEFAULT 'daily'
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_owner RECORD;
  v_health JSONB;
  v_recs JSONB;
  v_overdue_count INT;
  v_overdue_total NUMERIC;
  v_low_stock_count INT;
  v_stale_deals INT;
  v_tasks_due INT;
  v_lines JSONB[];
  v_incomplete_sources TEXT[] := ARRAY[]::TEXT[];
  v_result JSONB;
BEGIN
  -- (a) Business health (Session 13/14 compute_business_health).
  BEGIN
    SELECT * INTO v_health FROM current_business_health WHERE business_id = p_business_id;
  EXCEPTION WHEN OTHERS THEN
    v_health := NULL;
    v_incomplete_sources := array_append(v_incomplete_sources, 'business health');
  END;

  -- (b) Open recommendations (Session 13/14 open_recommendations).
  BEGIN
    SELECT COALESCE(jsonb_agg(r) FILTER (WHERE r->>'status' = 'open'), '[]'::jsonb)
      INTO v_recs
      FROM (
        SELECT row_to_json(x) AS r FROM (
          SELECT claim_id, rule_id, statement, severity, expected_impact
            FROM claims
           WHERE business_id = p_business_id AND status = 'open'
           ORDER BY (CASE severity WHEN 'critical' THEN 0 WHEN 'warning' THEN 1 ELSE 2 END), created_at DESC
           LIMIT 5
        ) x
      ) sub;
  EXCEPTION WHEN OTHERS THEN
    v_recs := '[]'::jsonb;
    v_incomplete_sources := array_append(v_incomplete_sources, 'recommendations');
  END;

  -- (c) Overdue invoices (real data, §22).
  BEGIN
    SELECT count(*), COALESCE(sum(balance), 0)
      INTO v_overdue_count, v_overdue_total
      FROM invoices
     WHERE business_id = p_business_id
       AND status NOT IN ('draft', 'cancelled', 'paid')
       AND balance > 0
       AND due_date < CURRENT_DATE;
  EXCEPTION WHEN OTHERS THEN
    v_overdue_count := 0; v_overdue_total := 0;
    v_incomplete_sources := array_append(v_incomplete_sources, 'invoices');
  END;

  -- (d) Low stock (real data).
  BEGIN
    SELECT count(*) INTO v_low_stock_count FROM products
     WHERE business_id = p_business_id
       AND low_stock_threshold IS NOT NULL
       AND stock <= low_stock_threshold;
  EXCEPTION WHEN OTHERS THEN
    v_low_stock_count := 0;
    v_incomplete_sources := array_append(v_incomplete_sources, 'inventory');
  END;

  -- (e) Stale deals > 14 days (the intelligence threshold).
  BEGIN
    SELECT count(*) INTO v_stale_deals FROM deals
     WHERE business_id = p_business_id
       AND stage NOT IN ('won', 'lost')
       AND updated_at < NOW() - INTERVAL '14 days';
  EXCEPTION WHEN OTHERS THEN
    v_stale_deals := 0;
    v_incomplete_sources := array_append(v_incomplete_sources, 'CRM deals');
  END;

  -- (f) Tasks due soon / overdue (real data).
  BEGIN
    SELECT count(*) INTO v_tasks_due FROM tasks
     WHERE business_id = p_business_id
       AND status NOT IN ('done', 'cancelled')
       AND due_date < NOW() + INTERVAL '2 days';
  EXCEPTION WHEN OTHERS THEN
    v_tasks_due := 0;
    v_incomplete_sources := array_append(v_incomplete_sources, 'tasks');
  END;

  -- ---- Compose plain-language lines (§0.2: sentences, not numbers). ----
  v_lines := '{}';
  IF v_health IS NOT NULL AND v_health ? 'overall_score' THEN
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object(
        'text', CASE
          WHEN (v_health->>'overall_score')::int >= 80 THEN 'Your business is healthy — score ' || (v_health->>'overall_score') || '/100.'
          WHEN (v_health->>'overall_score')::int >= 60 THEN 'Your business needs attention — score ' || (v_health->>'overall_score') || '/100.'
          ELSE 'Your business is at risk — score ' || (v_health->>'overall_score') || '/100.'
        END,
        'source', 'business_health_scores'
      )
    );
  END IF;
  IF v_overdue_count > 0 THEN
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object(
        'text', v_overdue_count || ' overdue invoice' || (CASE WHEN v_overdue_count > 1 THEN 's' ELSE '' END)
                 || ' totalling ' || to_char(v_overdue_total, 'FM999,999,999') || '.',
        'source', 'invoices', 'action', 'Send reminders', 'route', '/app/finance'
      )
    );
  END IF;
  IF v_low_stock_count > 0 THEN
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object(
        'text', v_low_stock_count || ' product' || (CASE WHEN v_low_stock_count > 1 THEN 's are' ELSE ' is' END)
                 || ' running low on stock.',
        'source', 'products', 'action', 'Reorder', 'route', '/app/inventory'
      )
    );
  END IF;
  IF v_stale_deals > 0 THEN
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object(
        'text', v_stale_deals || ' deal' || (CASE WHEN v_stale_deals > 1 THEN 's have' ELSE ' has' END)
                 || ' gone cold (no activity in 14+ days).',
        'source', 'deals', 'action', 'Follow up', 'route', '/app/crm'
      )
    );
  END IF;
  IF v_tasks_due > 0 THEN
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object(
        'text', v_tasks_due || ' task' || (CASE WHEN v_tasks_due > 1 THEN 's need' ELSE ' needs' END)
                 || ' attention in the next 2 days.',
        'source', 'tasks', 'action', 'Review', 'route', '/app/tasks'
      )
    );
  END IF;
  IF jsonb_array_length(COALESCE(v_recs, '[]'::jsonb)) > 0 THEN
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object(
        'text', jsonb_array_length(v_recs) || ' recommendation' || (CASE WHEN jsonb_array_length(v_recs) > 1 THEN 's' ELSE '' END)
                 || ' open on your Executive Cockpit.',
        'source', 'claims', 'action', 'Review', 'route', '/app/cockpit'
      )
    );
  END IF;

  -- Report partial coverage explicitly; failed source reads must never become a false all-clear.
  IF COALESCE(array_length(v_incomplete_sources, 1), 0) > 0 THEN
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object(
        'text', 'Some business information could not be checked (' || array_to_string(v_incomplete_sources, ', ') || '). Open Avenize to review the latest records.',
        'source', 'data_integrity', 'action', 'Review workspace', 'route', '/app'
      )
    );
  END IF;

  -- If nothing needs attention and every source was checked, say so honestly.
  IF jsonb_array_length(v_lines) = 0 THEN
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object('text', 'Nothing needs your attention right now. All clear.', 'source', 'digest')
    );
  END IF;

  -- Get the owner's email for delivery.
  SELECT u.email, s.name INTO v_owner
    FROM staff s JOIN auth.users u ON s.user_id = u.id
   WHERE s.business_id = p_business_id AND s.role = 'owner'
   LIMIT 1;

  v_result := jsonb_build_object(
    'authorized', true,
    'business_id', p_business_id,
    'digest_type', p_digest_type,
    'recipient_email', v_owner.email,
    'recipient_name', v_owner.name,
    'lines', v_lines,
    'stats', jsonb_build_object(
      'overall_score', CASE WHEN v_health ? 'overall_score' THEN (v_health->>'overall_score') ELSE NULL END,
      'overdue_invoices', v_overdue_count,
      'overdue_total', v_overdue_total,
      'low_stock', v_low_stock_count,
      'stale_deals', v_stale_deals,
      'tasks_due', v_tasks_due,
      'open_recommendations', jsonb_array_length(COALESCE(v_recs, '[]'::jsonb)),
      'unavailable_sources', to_jsonb(v_incomplete_sources)
    ),
    'recommendations', v_recs,
    'composed_at', NOW()
  );
  RETURN v_result;
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'compose_business_digest failed: %', SQLERRM;
  RETURN jsonb_build_object('authorized', false, 'error', 'DIGEST_COMPOSE_FAILED');
END;
$$;
REVOKE ALL ON FUNCTION public.compose_business_digest_internal(UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.compose_business_digest_internal(UUID, TEXT) TO service_role;

CREATE OR REPLACE FUNCTION public.compose_business_digest(
  p_business_id uuid,
  p_digest_type text DEFAULT 'daily'
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_staff record;
BEGIN
  SELECT * INTO v_staff FROM public.get_current_staff()
   WHERE business_id = p_business_id LIMIT 1;
  IF NOT FOUND OR v_staff.role NOT IN ('owner', 'admin') THEN
    RETURN jsonb_build_object('authorized', false);
  END IF;
  RETURN public.compose_business_digest_internal(p_business_id, p_digest_type);
END;
$function$;
REVOKE ALL ON FUNCTION public.compose_business_digest(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.compose_business_digest(UUID, TEXT) TO authenticated;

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
  v_preferences record;
  v_digest jsonb;
  v_log_id uuid;
  v_email_event_id uuid;
  v_business_name text;
  v_business_name_html text;
  v_summary_text text;
  v_summary_html text;
  v_digest_label text;
  v_is_service boolean := COALESCE(current_setting('request.jwt.claim.role', true), '') = 'service_role';
  v_last_queued timestamptz;
BEGIN
  IF p_digest_type IS NULL OR p_digest_type NOT IN ('daily', 'weekly') THEN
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

  PERFORM pg_advisory_xact_lock(hashtextextended(p_business_id::text || ':' || p_digest_type, 0));

  SELECT s.user_id, u.email, s.name
    INTO v_owner
    FROM public.staff s
    JOIN auth.users u ON u.id = s.user_id
   WHERE s.business_id = p_business_id
     AND s.role = 'owner'
     AND COALESCE(s.is_active, s.active, true) = true
   ORDER BY s.id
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

  v_digest := public.compose_business_digest_internal(p_business_id, p_digest_type);
  IF COALESCE((v_digest->>'authorized')::boolean, false) = false THEN
    RETURN jsonb_build_object('ok', false, 'error', 'DIGEST_COMPOSITION_FAILED');
  END IF;

  SELECT COALESCE(b.name, 'Your business') INTO v_business_name
    FROM public.businesses b WHERE b.id = p_business_id;
  v_business_name := COALESCE(v_business_name, 'Your business');
  v_business_name_html := replace(replace(replace(v_business_name, '&', '&amp;'), '<', '&lt;'), '>', '&gt;');
  v_digest_label := CASE WHEN p_digest_type = 'daily' THEN 'Your daily business summary' ELSE 'Your weekly business summary' END;

  SELECT COALESCE(string_agg(item.line->>'text', E'\n' ORDER BY item.ord), 'No new business updates.')
    INTO v_summary_text
    FROM jsonb_array_elements(COALESCE(v_digest->'lines', '[]'::jsonb)) WITH ORDINALITY AS item(line, ord);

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
      'business_name_html', v_business_name_html,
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
REVOKE ALL ON FUNCTION public.send_business_digest(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_business_digest(UUID, TEXT) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.run_scheduled_business_digests(p_digest_type text)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_business record;
  v_result jsonb;
  v_queued integer := 0;
  v_skipped integer := 0;
BEGIN
  IF p_digest_type IS NULL OR p_digest_type NOT IN ('daily', 'weekly') THEN
    RAISE EXCEPTION 'Invalid digest type';
  END IF;
  PERFORM set_config('request.jwt.claim.role', 'service_role', true);
  FOR v_business IN
    SELECT DISTINCT s.business_id
      FROM public.staff s
     WHERE s.role = 'owner'
       AND COALESCE(s.is_active, s.active, true) = true
     ORDER BY s.business_id
  LOOP
    v_result := public.send_business_digest(v_business.business_id, p_digest_type);
    IF COALESCE((v_result->>'queued')::boolean, false) THEN
      v_queued := v_queued + 1;
    ELSE
      v_skipped := v_skipped + 1;
    END IF;
  END LOOP;
  RETURN jsonb_build_object('digest_type', p_digest_type, 'queued', v_queued, 'skipped', v_skipped);
END;
$function$;
REVOKE ALL ON FUNCTION public.run_scheduled_business_digests(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.run_scheduled_business_digests(text) TO service_role;

-- Lagos is UTC+1: 07:00 UTC delivers at 08:00 local time.
DO $schedule$
BEGIN
  IF to_regnamespace('cron') IS NOT NULL THEN
    BEGIN
      PERFORM cron.unschedule('avenize-business-digest-daily');
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
    BEGIN
      PERFORM cron.unschedule('avenize-business-digest-weekly');
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
    PERFORM cron.schedule('avenize-business-digest-daily', '0 7 * * *',
      $$SELECT public.run_scheduled_business_digests('daily');$$);
    PERFORM cron.schedule('avenize-business-digest-weekly', '15 7 * * 1',
      $$SELECT public.run_scheduled_business_digests('weekly');$$);
  END IF;
END;
$schedule$;

COMMIT;
