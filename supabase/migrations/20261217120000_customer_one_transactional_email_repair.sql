-- Customer One transactional email — repair the delivery chain.
--
-- Production evidence (read-only probes against the live project, 2026-12-17):
--   * public.email_events has NO user_id column, but public.queue_email() inserts
--     one. Every call therefore raises `column "user_id" ... does not exist`.
--     email_events held 0 rows: no transactional email has ever been queued.
--     The canonical CREATE TABLE ... IF NOT EXISTS in 20260822170000 was a silent
--     no-op because an earlier, differently-shaped table already existed.
--   * transactional_email_templates holds 3 unrelated keys. Every template the
--     live triggers request (payment_receipt, payment_failed,
--     subscription_activated, subscription_cancelled, invite, welcome, ...) is
--     absent, and queue_email() returned NULL for an unknown key — a silent drop
--     with no error, no row and no log.
--   * Nothing in the product ever queues a welcome or invitation email, so an
--     invited employee could only join if the owner copied the link by hand.
--
-- The three breaks above are repaired here. The remaining delivery dependency is
-- operator-held credentials (RESEND_API_KEY / EMAIL_FROM and the
-- email_service_cron_secret vault entry) — email_pipeline_health() reports those
-- honestly instead of pretending the pipeline is healthy.
--
-- Idempotent: additive column, `on conflict (key) do nothing` seeds,
-- create-or-replace functions, dropped-then-created triggers.

-- ---------------------------------------------------------------------------
-- 1. Restore the shadowed column
-- ---------------------------------------------------------------------------
alter table public.email_events
  add column if not exists user_id uuid;

create index if not exists email_events_queued_status_idx
  on public.email_events (status, created_at)
  where status = 'queued';

-- ---------------------------------------------------------------------------
-- 2. Seed the templates the product actually requests
--    (key is UNIQUE on both the canonical and the live shape)
-- ---------------------------------------------------------------------------
insert into public.transactional_email_templates (key, subject, body_html, body_text) values
('welcome',
 'Welcome to {{product_name}} — your business is set up',
 '<h1>Welcome, {{name}}</h1><p>Your business <strong>{{business_name}}</strong> is ready. Avenize will now learn how your business works and show you what needs your attention.</p><p><a href="{{app_url}}">Open your workspace</a></p>',
 'Welcome, {{name}}. Your business {{business_name}} is ready. Open your workspace: {{app_url}}'),
('invite',
 '{{inviter_name}} invited you to {{business_name}} on Avenize',
 '<h1>You are invited</h1><p>{{inviter_name}} invited you to join <strong>{{business_name}}</strong> on Avenize.</p><p><a href="{{invite_url}}">Accept the invitation</a></p><p>If you were not expecting this, you can ignore this email.</p>',
 '{{inviter_name}} invited you to join {{business_name}} on Avenize. Accept: {{invite_url}}'),
('payment_receipt',
 'Payment received — {{plan_name}} ({{reference}})',
 '<h1>Payment received</h1><p>We received your payment of <strong>{{amount}}</strong> for <strong>{{plan_name}}</strong> ({{billing_cycle}}).</p><p>Reference: {{reference}}</p><p>Your plan is now active. Thank you for building with Avenize.</p>',
 'Payment received: {{amount}} for {{plan_name}} ({{billing_cycle}}). Reference: {{reference}}. Your plan is now active.'),
('payment_failed',
 'Your payment could not be completed ({{reference}})',
 '<h1>Payment not completed</h1><p>Your payment of <strong>{{amount}}</strong> for <strong>{{plan_name}}</strong> did not go through. No charge was made and your plan has not changed.</p><p>You can try again from your subscription page: {{app_url}}</p>',
 'Payment not completed: {{amount}} for {{plan_name}}. No charge was made. Try again: {{app_url}}'),
('subscription_activated',
 '{{plan_name}} is now active',
 '<h1>{{plan_name}} is active</h1><p>Your subscription to <strong>{{plan_name}}</strong> is now active. Next billing date: {{next_billing_date}}.</p><p>Every feature in your plan is unlocked: {{app_url}}</p>',
 '{{plan_name}} is active. Next billing date: {{next_billing_date}}.'),
('subscription_cancelled',
 'Your subscription has been cancelled',
 '<h1>Subscription cancelled</h1><p>Your <strong>{{plan_name}}</strong> subscription has been cancelled. You keep access until {{access_until}}.</p><p>You can reactivate any time: {{app_url}}</p>',
 'Your {{plan_name}} subscription has been cancelled. Access until {{access_until}}.'),
('quote_sent',
 'Quote {{quote_number}} from {{business_name}}',
 '<h1>You have a quote</h1><p>{{business_name}} sent you quote <strong>{{quote_number}}</strong> for {{amount}}.</p><p><a href="{{quote_url}}">Review and respond</a></p>',
 '{{business_name}} sent you quote {{quote_number}} for {{amount}}. Review: {{quote_url}}'),
('invoice_sent',
 'Invoice {{invoice_number}} from {{business_name}}',
 '<h1>New invoice</h1><p>{{business_name}} sent you invoice <strong>{{invoice_number}}</strong> for {{amount}}, due {{due_date}}.</p>',
 '{{business_name}} sent you invoice {{invoice_number}} for {{amount}}, due {{due_date}}.'),
('meeting_reminder',
 'Reminder: {{meeting_title}} at {{meeting_time}}',
 '<h1>Meeting reminder</h1><p><strong>{{meeting_title}}</strong> starts at {{meeting_time}}.</p><p><a href="{{meeting_url}}">Open the meeting</a></p>',
 'Reminder: {{meeting_title}} at {{meeting_time}}. {{meeting_url}}'),
('lead_notification',
 'New lead: {{lead_name}}',
 '<h1>New lead</h1><p><strong>{{lead_name}}</strong> ({{lead_source}}) just became a lead for {{business_name}}.</p><p><a href="{{app_url}}">Open your pipeline</a></p>',
 'New lead: {{lead_name}} ({{lead_source}}).'),
('task_assignment',
 'Task assigned: {{task_title}}',
 '<h1>New task</h1><p>{{assigner_name}} assigned you <strong>{{task_title}}</strong>.</p><p><a href="{{app_url}}">Open your tasks</a></p>',
 'New task: {{task_title}}.'),
('security_alert',
 'Security alert on your account',
 '<h1>Security alert</h1><p>{{alert_detail}}</p><p>If this was not you, secure your account immediately: {{app_url}}</p>',
 'Security alert: {{alert_detail}}'),
-- notify_email_channel() writes this key directly, and the renderer looks it up
-- by key. It was present in production but absent from the committed chain, so
-- a fresh chain queued notification emails that could not be rendered.
('notification',
 '{{subject}}',
 '<p><strong>{{subject}}</strong></p><p>{{message}}</p>',
 '{{subject}}\n\n{{message}}')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- 3. queue_email — a missing template must be observable, never silent
-- ---------------------------------------------------------------------------
create or replace function public.queue_email(
  p_business_id uuid,
  p_template text,
  p_recipient text,
  p_data jsonb default '{}'::jsonb,
  p_user_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_id uuid;
  v_subject text;
  v_claims jsonb;
  v_role text;
begin
  if p_recipient is null or position('@' in p_recipient) = 0 then
    return null;
  end if;

  -- Who is calling? Absence of a JWT subject is NOT proof of internal identity:
  -- an anon PostgREST request also has no auth.uid(). Inside a SECURITY DEFINER
  -- body current_user is always the owner, so the only reliable discriminator
  -- is the request role carried in the verified JWT claims.
  --
  --   no request context (trigger, cron, direct connection) -> internal, allow
  --   role = 'service_role'                                 -> privileged, allow
  --   role = 'anon'                                         -> deny
  --   role = 'authenticated' (or anything else)             -> membership required
  v_claims := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
  if v_claims is not null and v_claims <> '{}'::jsonb then
    v_role := v_claims ->> 'role';
    if v_role = 'anon' then
      raise exception 'Not authorized' using errcode = '42501';
    elsif v_role is distinct from 'service_role' then
      if auth.uid() is null
         or p_business_id is null
         or not exists (
              select 1 from public.get_current_staff() cs
               where cs.business_id = p_business_id
            ) then
        raise exception 'Not authorized' using errcode = '42501';
      end if;
    end if;
  end if;

  select subject into v_subject
    from public.transactional_email_templates
   where key = p_template and active;

  if v_subject is null then
    -- Record the drop so it is visible in the ledger and in
    -- email_pipeline_health(). Never raise: an email must not break the
    -- business write that triggered it.
    insert into public.email_events (business_id, user_id, template, recipient, subject, payload, status, error)
    values (p_business_id, coalesce(p_user_id, auth.uid()), p_template, p_recipient, null,
            coalesce(p_data, '{}'::jsonb), 'failed', 'template_missing: ' || coalesce(p_template, '(null)'));
    return null;
  end if;

  insert into public.email_events (business_id, user_id, template, recipient, subject, payload, status)
  values (p_business_id, coalesce(p_user_id, auth.uid()), p_template, p_recipient, v_subject,
          coalesce(p_data, '{}'::jsonb), 'queued')
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.queue_email(uuid, text, text, jsonb, uuid) from public, anon;
grant execute on function public.queue_email(uuid, text, text, jsonb, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 4. Fan-out: use the vault cron secret when the service-key GUC is absent.
--    A queued row with no reachable delivery path stays queued (honest) rather
--    than being reported as sent.
-- ---------------------------------------------------------------------------
create or replace function public.fanout_email_event()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_edge_url text := 'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/email-service';
  v_service_key text;
  v_cron_secret text;
begin
  if new.status <> 'queued' then
    return new;
  end if;

  begin
    select decrypted_secret into v_cron_secret
      from vault.decrypted_secrets
     where name = 'email_service_cron_secret'
       and nullif(decrypted_secret, '') is not null
     limit 1;
  exception when others then
    v_cron_secret := null;
  end;

  if v_cron_secret is not null then
    perform net.http_post(
      url := v_edge_url,
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', v_cron_secret),
      body := jsonb_build_object('action', 'send', 'emailEventId', new.id)
    );
    return new;
  end if;

  v_service_key := current_setting('app.avenize_service_key', true);
  if v_service_key is not null and btrim(v_service_key) <> '' then
    perform net.http_post(
      url := v_edge_url,
      headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || v_service_key),
      body := jsonb_build_object('action', 'send', 'emailEventId', new.id)
    );
  end if;

  return new;
exception when others then
  -- Delivery infrastructure must never break the business write. The row stays
  -- queued and the pg_cron drain retries it.
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Invitation email — the invited employee must actually receive it
-- ---------------------------------------------------------------------------
create or replace function public.queue_invitation_email()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_business_name text;
  v_inviter text;
begin
  if new.email is null or btrim(new.email) = '' then
    return new;
  end if;

  -- Never send a link that is already dead when it is created.
  if new.expires_at is not null and new.expires_at <= now() then
    return new;
  end if;

  -- Two live invitations for the same address in one business is a
  -- double-click, not an intent. The row is still created (the link works);
  -- only the duplicate send is suppressed. A deliberate re-invite after the
  -- first is used or expired does send, because this guard no longer matches.
  if exists (
    select 1 from public.invites i
     where i.business_id = new.business_id
       and i.email = new.email
       and i.id <> new.id
       and coalesce(i.used, false) = false
       and (i.expires_at is null or i.expires_at > now())
  ) then
    return new;
  end if;

  select name into v_business_name from public.businesses where id = new.business_id;

  select coalesce(nullif(btrim(coalesce(s.full_name, '')), ''), nullif(btrim(coalesce(s.name, '')), ''), 'A teammate')
    into v_inviter
    from public.staff s
   where s.id = new.created_by;

  perform public.queue_email(
    new.business_id,
    'invite',
    new.email,
    jsonb_build_object(
      'inviter_name', coalesce(v_inviter, 'A teammate'),
      'business_name', coalesce(v_business_name, 'their business'),
      'invite_url', 'https://app.avenize.com/join/' || new.token
    ),
    null
  );

  return new;
exception when others then
  return new;
end;
$$;

drop trigger if exists invites_queue_email on public.invites;
create trigger invites_queue_email
  after insert on public.invites
  for each row
  execute function public.queue_invitation_email();

-- ---------------------------------------------------------------------------
-- 6. Welcome email — the founding owner, once per business
-- ---------------------------------------------------------------------------
create or replace function public.queue_welcome_email()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_business_name text;
begin
  if new.role is distinct from 'owner' then
    return new;
  end if;
  if new.email is null or btrim(new.email) = '' then
    return new;
  end if;
  -- Only the founding owner: a later staff row (subsidiary, re-invite) must not
  -- re-send the welcome email.
  if exists (
    select 1 from public.staff s
     where s.business_id = new.business_id and s.id <> new.id
  ) then
    return new;
  end if;

  select name into v_business_name from public.businesses where id = new.business_id;

  perform public.queue_email(
    new.business_id,
    'welcome',
    new.email,
    jsonb_build_object(
      'name', coalesce(nullif(btrim(coalesce(new.full_name, '')), ''), nullif(btrim(coalesce(new.name, '')), ''), 'there'),
      'business_name', coalesce(v_business_name, 'your business'),
      'product_name', 'Avenize',
      'app_url', 'https://app.avenize.com/app'
    ),
    new.user_id
  );

  return new;
exception when others then
  return new;
end;
$$;

drop trigger if exists staff_queue_welcome_email on public.staff;
create trigger staff_queue_welcome_email
  after insert on public.staff
  for each row
  execute function public.queue_welcome_email();

-- ---------------------------------------------------------------------------
-- 7. Honest pipeline health — which link is actually broken
-- ---------------------------------------------------------------------------
create or replace function public.email_pipeline_health()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_admin boolean := false;
  v_required text[] := array['welcome','invite','payment_receipt','payment_failed',
                             'subscription_activated','subscription_cancelled','notification'];
  v_missing text[];
  v_queued int;
  v_failed int;
  v_template_failures int;
  v_sent int;
  v_vault_secret boolean := false;
  v_cron_job boolean := false;
begin
  begin
    v_admin := coalesce(public.is_platform_admin(), false);
  exception when others then
    v_admin := false;
  end;
  if not v_admin then
    begin
      v_admin := coalesce(public.is_riverways_admin(auth.uid()), false);
    exception when others then
      v_admin := false;
    end;
  end if;
  if not v_admin then
    return jsonb_build_object('authorized', false);
  end if;

  select coalesce(array_agg(k), '{}'::text[]) into v_missing
    from unnest(v_required) as k
   where not exists (
     select 1 from public.transactional_email_templates t where t.key = k and t.active
   );

  select count(*) filter (where status = 'queued'),
         count(*) filter (where status = 'failed'),
         count(*) filter (where status = 'sent')
    into v_queued, v_failed, v_sent
    from public.email_events;

  select count(*) into v_template_failures
    from public.email_events
   where status = 'failed' and coalesce(error, '') like 'template_missing:%';

  begin
    select exists (
      select 1 from vault.decrypted_secrets
       where name = 'email_service_cron_secret'
         and nullif(decrypted_secret, '') is not null
    ) into v_vault_secret;
  exception when others then
    v_vault_secret := false;
  end;

  begin
    select exists (
      select 1 from cron.job
       where command ilike '%email-service%' and active
    ) into v_cron_job;
  exception when others then
    v_cron_job := false;
  end;

  return jsonb_build_object(
    'authorized', true,
    'templates_missing', to_jsonb(v_missing),
    'queued', v_queued,
    'failed', v_failed,
    'template_missing_failures', v_template_failures,
    'sent', v_sent,
    'drain_job_present', v_cron_job,
    'drain_secret_present', v_vault_secret,
    'delivery_ready', (cardinality(v_missing) = 0 and v_cron_job and v_vault_secret),
    'operator_action', case
      when cardinality(v_missing) > 0 then 'templates missing: apply this migration'
      when not v_cron_job then 'no active pg_cron drain job for email-service'
      when not v_vault_secret then 'set vault secret email_service_cron_secret to the edge function EMAIL_SERVICE_CRON_SECRET'
      else 'none'
    end
  );
end;
$$;

revoke all on function public.email_pipeline_health() from public, anon;
grant execute on function public.email_pipeline_health() to authenticated, service_role;
